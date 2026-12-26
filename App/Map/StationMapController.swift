@preconcurrency import MapLibre
import SwiftUI
import UIKit

/// Giữ bản đồ MapLibre, đặt ghim, vẽ đường và xin quyền vị trí. Không biết gì về cách lưu trạm.
@MainActor
final class StationMapController: NSObject {
    let mapView: MLNMapView
    var onTapStation: (Station.ID) -> Void = { _ in }
    var onTapEmpty: () -> Void = {}
    var onLocationDenied: () -> Void = {}
    var onLocation: (CLLocation) -> Void = { _ in }

    private let locationManager = CLLocationManager()
    private var goToUserWhenKnown = false
    private var isVisible = true

    private var stations: [Station] = []
    private var selectedID: Station.ID?
    private var shown: [String: StationAnnotation] = [:]
    private var groupedZoom = -1.0
    private var placedCamera = false
    private var placePin: PlaceAnnotation?
    private var parkingPin: ParkingAnnotation?
    private var route: Route?
    private var isFollowing = false

    /// Dưới mức này một điểm màn hình là vài chục mét, lưu chỗ sẽ lệch.
    static let minimumZoomToSave = 13.0

    override init() {
        mapView = .themed()
        super.init()

        mapView.delegate = self
        liftAttribution(above: nil)

        if let camera = savedCamera {
            mapView.setCenter(camera.center, zoomLevel: camera.zoom, animated: false)
            placedCamera = true
        } else {
            mapView.setCenter(CLLocationCoordinate2D(latitude: 16, longitude: 106.3), zoomLevel: 4.4, animated: false)
        }

        listenForTaps()
        locationManager.delegate = self
    }

    /// Nút ghi nguồn bản đồ. Lúc đang chạy không có thanh tab, nên cho nằm ngay trên thanh chỉ đường.
    func liftAttribution(above barHeight: CGFloat?) {
        mapView.attributionButtonMargins = CGPoint(x: 18, y: barHeight.map { $0 + 52 } ?? 86)
    }

    // MARK: Ghim

    func update(stations: [Station], selectedID: Station.ID?) {
        guard stations != self.stations || selectedID != self.selectedID else { return }
        self.stations = stations
        self.selectedID = selectedID
        regroup()
    }

    func update(place: Place?) {
        guard place != placePin?.place else { return }
        if let placePin { mapView.removeAnnotation(placePin) }
        placePin = place.map(PlaceAnnotation.init)
        if let placePin { mapView.addAnnotation(placePin) }
    }

    func update(parking: Parking?) {
        guard parking != parkingPin?.parking else { return }
        if let parkingPin { mapView.removeAnnotation(parkingPin) }
        parkingPin = parking.map(ParkingAnnotation.init)
        if let parkingPin { mapView.addAnnotation(parkingPin) }
    }

    private func regroup() {
        groupedZoom = mapView.zoomLevel
        var next: [String: StationAnnotation] = [:]
        var added: [StationAnnotation] = []
        for group in StationGroup.make(from: stations, zoom: groupedZoom, selected: selectedID) {
            let isSelected = group.isSingle && group.stations[0].id == selectedID
            let annotation = StationAnnotation(group: group, isSelected: isSelected)
            // Ghim không đổi thì để yên, chỉ thêm bớt phần khác, cho khỏi nháy.
            if let old = shown[annotation.key] {
                next[annotation.key] = old
            } else {
                next[annotation.key] = annotation
                added.append(annotation)
            }
        }
        let removed = shown.filter { next[$0.key] == nil }.map(\.value)
        shown = next
        if !removed.isEmpty { mapView.removeAnnotations(removed) }
        if !added.isEmpty { mapView.addAnnotations(added) }
    }

    /// Một chỗ nghe chạm duy nhất nằm trên bản đồ, ghim không tự nghe.
    /// Để ghim tự nghe thì trên iOS 26 app văng trong `-[UIGestureRecognizer _delayTouchesForEvent:inPhase:]`
    /// (cùng lỗi với https://developer.apple.com/forums/thread/764352, Apple chưa nói nguyên nhân),
    /// nên cũng tắt luôn việc giữ lại chạm của các cử chỉ trên bản đồ.
    private func listenForTaps() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedMap))
        for other in mapView.gestureRecognizers ?? [] {
            other.delaysTouchesEnded = false
            guard let other = other as? UITapGestureRecognizer else { continue }
            if other.numberOfTapsRequired > 1 {
                tap.require(toFail: other)
            } else if other.numberOfTouchesRequired == 1 {
                // MapLibre tự chọn ghim khi chạm một ngón, app đã làm việc đó rồi.
                other.isEnabled = false
            }
        }
        tap.delaysTouchesEnded = false
        mapView.addGestureRecognizer(tap)
    }

    @objc private func tappedMap(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: mapView)
        // Vùng chạm mỗi ghim rộng 48 điểm. Hai ghim sát nhau thì lấy ghim gần ngón tay hơn.
        let nearest = shown.values
            .map { (group: $0.group, distance: distance(from: point, to: $0)) }
            .min { $0.distance < $1.distance }
        if let nearest, nearest.distance <= 24 {
            tapped(nearest.group)
        } else {
            onTapEmpty()
        }
    }

    private func distance(from point: CGPoint, to annotation: StationAnnotation) -> CGFloat {
        let place = mapView.convert(annotation.coordinate, toPointTo: mapView)
        let lift = annotation.group.isSingle ? PinArt.tipOffset : 0
        return hypot(point.x - place.x, point.y - (place.y - lift))
    }

    private func tapped(_ group: StationGroup) {
        if group.isSingle || mapView.zoomLevel >= mapView.maximumZoomLevel - 0.5 {
            onTapStation(group.stations[0].id)
        } else {
            onTapEmpty()
            show(group.stations, animated: true)
        }
    }

    // MARK: Đường đi

    func update(route: Route?) {
        guard route != self.route else { return }
        self.route = route
        drawRoute()
    }

    private func drawRoute() {
        mapView.style?.setLine("duong-di", points: route?.points ?? [], color: 0x58b4ff)
    }

    /// Đưa cả đường vào khung nhìn, chừa chỗ cho thẻ ở dưới.
    func fitRoute(above cardHeight: CGFloat) {
        guard let route else { return }
        // Dưới thẻ là thanh tab và mép máy (100), trên thẻ là nút vị trí (54), thêm chút cho thoáng.
        mapView.show(route.points, margins: UIEdgeInsets(top: 135, left: 40, bottom: cardHeight + 165, right: 40), animated: true)
    }

    /// Bản đồ chạy theo xe và xoay theo hướng đi. Kéo bản đồ thì thôi theo, bấm nút vị trí để theo lại.
    func follow() {
        isFollowing = true
        guard let location = mapView.userLocation?.location else { return }
        mapView.setCenter(
            location.coordinate, zoomLevel: max(zoom, 16),
            direction: location.course >= 0 ? location.course : mapView.direction, animated: true
        ) { [weak self] in
            guard let self, self.isFollowing else { return }
            self.mapView.setUserTrackingMode(.followWithCourse, animated: true, completionHandler: nil)
        }
    }

    func stopFollowing() {
        guard isFollowing else { return }
        isFollowing = false
        mapView.setUserTrackingMode(.none, animated: false, completionHandler: nil)
        mapView.setDirection(0, animated: true)
    }

    // MARK: Khung nhìn

    var center: CLLocationCoordinate2D { mapView.centerCoordinate }
    var zoom: Double { mapView.zoomLevel }

    func zoomInToSave() {
        mapView.setCenter(center, zoomLevel: Self.minimumZoomToSave + 2, animated: true)
    }

    func show(_ point: GeoPoint) {
        mapView.setCenter(CLLocationCoordinate2D(point), zoomLevel: max(zoom, 14), animated: true)
    }

    /// Thấy cả chỗ mình đứng lẫn chỗ xe đỗ. Xe ở xa quá thì chỉ tới chỗ xe.
    func show(_ parking: Parking) {
        guard let here = userLocation.map({ GeoPoint($0.coordinate) }), here.distance(to: parking.point) < 30 else {
            return mapView.setCenter(CLLocationCoordinate2D(parking.point), zoomLevel: max(zoom, 16), animated: true)
        }
        mapView.show(
            [here, parking.point], margins: UIEdgeInsets(top: 135, left: 60, bottom: 280, right: 60), animated: true)
    }

    private func show(_ stations: [Station], animated: Bool) {
        mapView.show(
            stations.map(\.point), margins: UIEdgeInsets(top: 180, left: 40, bottom: 160, right: 40), animated: animated)
    }

    private var savedCamera: (center: CLLocationCoordinate2D, zoom: Double)? {
        get {
            let values = (UserDefaults.standard.array(forKey: "khung-nhin") ?? []).compactMap { Double("\($0)") }
            guard values.count == 3 else { return nil }
            return (CLLocationCoordinate2D(latitude: values[0], longitude: values[1]), values[2])
        }
        set {
            guard let newValue else { return }
            UserDefaults.standard.set(
                [newValue.center.latitude, newValue.center.longitude, newValue.zoom], forKey: "khung-nhin")
        }
    }

    // MARK: Vị trí

    /// Rời tab Bản đồ thì ngừng lấy GPS cho đỡ tốn pin.
    func setVisible(_ visible: Bool) {
        isVisible = visible
        refreshUserLocation()
    }

    func askForLocationIfNeeded() {
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
    }

    var userLocation: CLLocation? { mapView.userLocation?.location }

    /// Có quyền rồi hoặc đang hỏi thì trả về true.
    func requestLocation() -> Bool {
        askForLocationIfNeeded()
        let status = locationManager.authorizationStatus
        return status != .denied && status != .restricted
    }

    func goToUser() {
        if isFollowing { return follow() }
        switch locationManager.authorizationStatus {
        case .notDetermined:
            goToUserWhenKnown = true
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            goToUserWhenKnown = true
            moveToUserIfKnown()
        default:
            onLocationDenied()
        }
    }

    private func moveToUserIfKnown() {
        guard goToUserWhenKnown, let location = mapView.userLocation?.location else { return }
        goToUserWhenKnown = false
        mapView.setCenter(location.coordinate, zoomLevel: max(zoom, 15.5), animated: true)
    }

    private func refreshUserLocation() {
        let status = locationManager.authorizationStatus
        let allowed = status == .authorizedWhenInUse || status == .authorizedAlways
        let wanted = allowed && isVisible
        if mapView.showsUserLocation != wanted { mapView.showsUserLocation = wanted }
    }
}

extension StationMapController: @preconcurrency MLNMapViewDelegate {
    func mapView(_ mapView: MLNMapView, viewFor annotation: any MLNAnnotation) -> MLNAnnotationView? {
        if let annotation = annotation as? PlaceAnnotation { return PlaceAnnotationView(annotation) }
        if let annotation = annotation as? ParkingAnnotation { return ParkingAnnotationView(annotation) }
        guard let annotation = annotation as? StationAnnotation else { return nil }
        let view = mapView.dequeueReusableAnnotationView(withIdentifier: StationAnnotationView.reuseID)
            as? StationAnnotationView ?? StationAnnotationView(reuseIdentifier: StationAnnotationView.reuseID)
        view.show(annotation) { [weak self] in self?.tapped($0) }
        return view
    }

    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        drawRoute()
        guard !placedCamera else { return }
        placedCamera = true
        show(stations, animated: false)
    }

    func mapViewRegionIsChanging(_ mapView: MLNMapView) {
        if abs(mapView.zoomLevel - groupedZoom) > 0.2 { regroup() }
    }

    func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
        if abs(mapView.zoomLevel - groupedZoom) > 0.01 { regroup() }
        if placedCamera { savedCamera = (center, zoom) }
    }

    func mapView(_ mapView: MLNMapView, didUpdate userLocation: MLNUserLocation?) {
        moveToUserIfKnown()
        if let location = userLocation?.location { onLocation(location) }
    }
}

extension StationMapController: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshUserLocation()
    }
}

extension CLLocationCoordinate2D {
    init(_ point: GeoPoint) {
        self.init(latitude: point.latitude, longitude: point.longitude)
    }
}

extension GeoPoint {
    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

final class PlaceAnnotation: MLNPointAnnotation {
    let place: Place

    init(_ place: Place) {
        self.place = place
        super.init()
        coordinate = CLLocationCoordinate2D(place.point)
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}

final class PlaceAnnotationView: MLNAnnotationView {
    init(_ annotation: PlaceAnnotation) {
        super.init(annotation: annotation, reuseIdentifier: nil)
        let image = UIImageView(image: PinArt.place)
        frame = image.frame
        addSubview(image)
        centerOffset = CGVector(dx: 0, dy: -PinArt.tipOffset)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = annotation.place.title
        layer.zPosition = 2
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}

final class ParkingAnnotation: MLNPointAnnotation {
    let parking: Parking

    init(_ parking: Parking) {
        self.parking = parking
        super.init()
        coordinate = CLLocationCoordinate2D(parking.point)
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}

final class ParkingAnnotationView: MLNAnnotationView {
    init(_ annotation: ParkingAnnotation) {
        super.init(annotation: annotation, reuseIdentifier: nil)
        let image = UIImageView(image: PinArt.bike)
        frame = image.frame
        addSubview(image)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "Chỗ xe đỗ"
        layer.zPosition = 2
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}

final class StationAnnotation: MLNPointAnnotation {
    let group: StationGroup
    let isSelected: Bool
    let key: String

    init(group: StationGroup, isSelected: Bool) {
        self.group = group
        self.isSelected = isSelected
        // Đủ mọi thứ làm ghim trông khác đi: trạm nào, loại gì, tên gì, có đang chọn không.
        key = group.stations.map { "\($0.id)|\($0.kind.rawValue)|\($0.title)" }.joined(separator: "\n") + "\n\(isSelected)"
        super.init()
        coordinate = CLLocationCoordinate2D(latitude: group.latitude, longitude: group.longitude)
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}

final class StationAnnotationView: MLNAnnotationView {
    static let reuseID = "tram"

    private let image = UIImageView(frame: CGRect(origin: .zero, size: PinArt.canvas))
    private var group: StationGroup?
    private var onActivate: (StationGroup) -> Void = { _ in }

    override init(reuseIdentifier: String?) {
        super.init(reuseIdentifier: reuseIdentifier)
        frame = image.frame
        addSubview(image)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }

    /// `onActivate` chỉ dành cho VoiceOver. Chạm thường do bản đồ nghe.
    func show(_ annotation: StationAnnotation, onActivate: @escaping (StationGroup) -> Void) {
        let group = annotation.group
        self.group = group
        self.onActivate = onActivate
        if group.isSingle {
            let station = group.stations[0]
            image.image = PinArt.pin(station.kind, selected: annotation.isSelected)
            centerOffset = CGVector(dx: 0, dy: -PinArt.tipOffset)
            accessibilityLabel = "\(station.kind.label): \(station.title)"
        } else {
            image.image = PinArt.cluster(group)
            centerOffset = .zero
            accessibilityLabel = "\(group.stations.count) trạm sạc"
        }
        // Luôn nằm trên chấm xanh vị trí, để đứng ngay trạm vẫn thấy ghim.
        layer.zPosition = annotation.isSelected ? 2 : 1
    }

    override func accessibilityActivate() -> Bool {
        guard let group else { return false }
        onActivate(group)
        return true
    }
}

struct StationMapView: UIViewRepresentable {
    let controller: StationMapController
    let stations: [Station]
    let selectedID: Station.ID?
    let place: Place?
    let parking: Parking?
    let route: Route?

    func makeUIView(context: Context) -> MLNMapView {
        controller.mapView
    }

    func updateUIView(_ uiView: MLNMapView, context: Context) {
        controller.update(stations: stations, selectedID: selectedID)
        controller.update(place: place)
        controller.update(parking: parking)
        controller.update(route: route)
    }
}
