import CoreLocation
import SwiftUI

struct MapScreen: View {
    @Bindable var model: AppModel
    let map: StationMapController

    @State private var query = ""
    @State private var addresses = AddressSearch()
    @State private var keyboardShown = false
    @State private var panelHeight: CGFloat = 0
    /// Chỗ mình đang đứng, chỉ theo dõi lúc mở thẻ chỗ đỗ xe.
    @State private var here: GeoPoint?
    @FocusState private var searching: Bool
    @Environment(\.openURL) private var openURL

    private var directions: Directions { model.directions }

    var body: some View {
        ZStack {
            StationMapView(
                controller: map, stations: shownStations, selectedID: model.selectedID,
                place: model.place, parking: model.openParking, route: directions.route
            )
            .ignoresSafeArea()

            if model.selectedID == nil && model.place == nil && model.openParking == nil {
                CenterMark()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            VStack(spacing: 8) {
                if !directions.isActive && model.openParking == nil { search }
                if directions.isRiding {
                    TurnBanner(directions: directions)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                if !searching {
                    VStack(alignment: .trailing, spacing: 10) {
                        if !keyboardShown {
                            if canShowParking { parkingButton }
                            locateButton
                        }
                        bottomPanel
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { panelHeight = $0 }
                    }
                }
            }
            .padding(.horizontal, 16)
            // Đang chạy thì không có hai tab nhỏ ở đầu màn hình.
            .padding(.top, directions.isRiding ? 5 : SectionPicker.height + 5)
            // Chừa chỗ cho thanh tab. Đang gõ hoặc đang chạy thì không có thanh tab.
            .padding(.bottom, keyboardShown || directions.isRiding ? 8 : 66)
        }
        .animation(.smooth(duration: 0.25), value: model.selectedID)
        .animation(.smooth(duration: 0.25), value: model.place)
        .animation(.smooth(duration: 0.25), value: model.openParking)
        .animation(.smooth(duration: 0.25), value: model.draft != nil)
        .animation(.smooth(duration: 0.25), value: directions.phase)
        .animation(.smooth(duration: 0.25), value: directions.isActive)
        .animation(.smooth(duration: 0.25), value: directions.isRiding)
        .onChange(of: directions.route) { fitRoute() }
        // Mở từ nút trên bản đồ, hoặc từ "Xem chỗ đỗ xe" bên tab Xe.
        .onChange(of: model.openParking) { _, parking in
            guard let parking else { return }
            closeSearch()
            here = map.userLocation.map { GeoPoint($0.coordinate) }
            map.show(parking)
        }
        // Kéo pin làm thẻ cao lên hoặc thấp xuống, không canh lại thì nút vị trí che mất ghim nơi đến.
        .onChange(of: panelHeight) {
            fitRoute()
            map.liftAttribution(above: directions.isRiding ? panelHeight : nil)
        }
        .onChange(of: directions.isRiding) { _, riding in
            // Đang chạy mà màn hình tự tắt thì mất đường.
            UIApplication.shared.isIdleTimerDisabled = riding
            if riding { map.follow() } else { map.stopFollowing() }
            map.liftAttribution(above: riding ? panelHeight : nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
        .onAppear {
            map.onTapStation = { id in
                closeSearch()
                if !directions.isActive { model.select(id) }
            }
            map.onTapEmpty = {
                closeSearch()
                if !directions.isActive { model.select(nil) }
            }
            map.onLocationDenied = {
                model.toast = Toast(text: "Chưa cho app xem vị trí", actionTitle: "Mở Cài đặt") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            map.onLocation = { location in
                directions.locationChanged(location)
                if model.openParking != nil { here = GeoPoint(location.coordinate) }
            }
            map.askForLocationIfNeeded()
        }
    }

    /// Đang chỉ đường thì chỉ để lại chỗ tới và các trạm cần ghé cho khỏi rối.
    private var shownStations: [Station] {
        guard directions.isActive else { return model.book.stations }
        let kept = Set(directions.stops.map(\.id) + [directions.destination?.stationID].compactMap(\.self))
        return model.book.stations.filter { kept.contains($0.id) }
    }

    private var search: some View {
        MapSearch(
            query: $query, focused: $searching, stations: model.book.stations, addresses: addresses,
            onFindAddress: { addresses.find(query, near: GeoPoint(map.center)) },
            onPickStation: { station in
                closeSearch()
                model.select(station.id)
                map.show(station.point)
            },
            onPickPlace: { place in
                closeSearch()
                model.select(place)
                map.show(place.point)
            })
    }

    private func closeSearch() {
        query = ""
        searching = false
        addresses.clear()
    }

    private var locateButton: some View {
        roundButton("Về chỗ mình đang đứng", action: map.goToUser) {
            Image(systemName: "location.fill")
                .font(.system(size: 16))
                .foregroundStyle(Theme.mapBlue)
        }
    }

    /// Đang ghi chuyến hay đang chỉ đường thì xe đang ở ngay đây, không phải tìm.
    private var canShowParking: Bool {
        model.tracker.parking != nil && model.openParking == nil && !directions.isActive && !model.trips.isRecording
    }

    private var parkingButton: some View {
        roundButton("Xem chỗ đỗ xe", action: model.showParking) {
            Image("icon-xe-may")
                .resizable()
                .frame(width: 21, height: 21)
                .foregroundStyle(Theme.bikeOrange)
        }
        .transition(.opacity)
    }

    private func roundButton(
        _ label: String, action: @escaping () -> Void, @ViewBuilder icon: () -> some View
    ) -> some View {
        Button(action: action) {
            icon()
                .frame(width: 38, height: 38)
                .glassEffect(.regular.tint(Theme.glass).interactive(), in: .circle)
                .padding(3)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.trailing, -3)
        .accessibilityLabel(label)
    }

    private var honk: (() -> Void)? {
        guard model.bike.state != .unpaired else { return nil }
        return { model.honk() }
    }

    @ViewBuilder
    private var bottomPanel: some View {
        if directions.isRiding {
            RideBar(directions: directions, onEnd: directions.close)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if directions.isActive {
            RouteCard(
                directions: directions,
                onSettle: directions.settle,
                onClose: directions.close,
                onRetry: startDirections,
                onOpenGoogleMaps: openGoogleMaps)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let station = model.selected {
            StationCard(model: model, station: station, onDirections: startDirections)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let place = model.place {
            PlaceCard(place: place, onDirections: startDirections)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let parking = model.openParking {
            ParkingCard(
                text: Wording.parking(parking, from: here), onWalk: startDirections,
                onHonk: honk, onClose: { model.select(nil) })
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            Button(action: saveHere) {
                Label {
                    Text("Lưu chỗ này")
                } icon: {
                    Image(StationKind.other.iconName).resizable().frame(width: 19, height: 19).accessibilityHidden(true)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .frame(height: 38)
                .glassEffect(.regular.tint(Color(hex: 0x1c5a38).opacity(0.7)).interactive(), in: .capsule)
                .padding(3)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
        }
    }

    private func saveHere() {
        guard map.zoom >= StationMapController.minimumZoomToSave else {
            map.zoomInToSave()
            model.toast = Toast(text: "Dời dấu cộng tới đúng chỗ rồi bấm lại")
            return
        }
        model.addStation(at: map.center)
    }

    // MARK: Chỉ đường

    private func startDirections() {
        guard map.requestLocation() else {
            map.onLocationDenied()
            return
        }
        model.startDirections()
        // Đứng yên thì máy không báo vị trí mới, nên dùng luôn vị trí đang có.
        if let location = map.userLocation { directions.locationChanged(location) }
    }

    /// Thẻ chỉ đường cao thấp tùy nội dung, nên đợi nó đứng yên rồi mới canh khung.
    private func fitRoute() {
        Task {
            try? await Task.sleep(for: .seconds(0.35))
            if directions.isActive, !directions.isRiding { map.fitRoute(above: panelHeight) }
        }
    }

    /// Phòng khi máy chủ tìm đường không trả lời.
    /// https://developers.google.com/maps/documentation/urls/get-started
    private func openGoogleMaps() {
        guard let point = directions.destination?.point else { return }
        var link = URLComponents(string: "https://www.google.com/maps/dir/")!
        link.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: "\(point.latitude),\(point.longitude)"),
            URLQueryItem(name: "travelmode", value: directions.isOnFoot ? "walking" : "two-wheeler"),
        ]
        guard let url = link.url else { return }
        openURL(url) { opened in
            if !opened { model.toast = Toast(text: "Không mở được Google Maps") }
        }
    }
}

/// Dấu cộng giữa bản đồ: "Lưu chỗ này" lưu đúng điểm này.
private struct CenterMark: View {
    var body: some View {
        ZStack {
            Capsule().frame(width: 18, height: 2)
            Capsule().frame(width: 2, height: 18)
        }
        .foregroundStyle(Theme.ink)
        .shadow(color: .black, radius: 2)
        .accessibilityHidden(true)
    }
}

/// Ô tìm: trạm thì ra ngay khi gõ, địa chỉ thì bấm mới hỏi máy chủ.
struct MapSearch: View {
    @Binding var query: String
    var focused: FocusState<Bool>.Binding
    let stations: [Station]
    let addresses: AddressSearch
    let onFindAddress: () -> Void
    let onPickStation: (Station) -> Void
    let onPickPlace: (Place) -> Void

    @State private var listHeight: CGFloat = 0

    private var results: [Station] {
        stations.filter { $0.matches(query) }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var hasQuery: Bool { !trimmed.isEmpty }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.sub)
                TextField(
                    "Tìm trạm hoặc địa chỉ", text: $query,
                    prompt: Text("Tìm trạm hoặc địa chỉ").foregroundStyle(Theme.sub))
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink)
                    .focused(focused)
                    .submitLabel(.search)
                    .onSubmit(onFindAddress)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Tìm trạm hoặc địa chỉ")
                if hasQuery || focused.wrappedValue {
                    Button {
                        query = ""
                        focused.wrappedValue = false
                        addresses.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(Theme.sub)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -14)
                    .accessibilityLabel("Đóng tìm kiếm")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .contentShape(.rect)
            .onTapGesture { focused.wrappedValue = true }
            .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 16))

            if hasQuery { resultList }
        }
    }

    private var resultList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(results) { station in
                    Button { onPickStation(station) } label: {
                        row(title: station.title, subtitle: station.subtitle) {
                            Image(station.kind.iconName)
                                .resizable()
                                .foregroundStyle(Color(hex: station.kind.colors.main))
                        }
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Color.white.opacity(0.1))
                }
                addressRows
            }
            .padding(.horizontal, 15)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: min(listHeight, 290))
        .padding(.vertical, 3)
        .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private var addressRows: some View {
        // Gõ khác đi rồi thì kết quả cũ không còn đúng, mời tìm lại.
        switch addresses.askedFor == trimmed ? addresses.phase : .idle {
        case .idle:
            Button(action: onFindAddress) {
                row(title: "Tìm địa chỉ “\(trimmed)”", subtitle: "") {
                    Image(systemName: "magnifyingglass").resizable().scaledToFit().foregroundStyle(Theme.mapBlue)
                }
            }
            .buttonStyle(.plain)
        case .asking:
            HStack(spacing: 10) {
                ProgressView().tint(Theme.sub).frame(width: 20)
                Text("Đang tìm địa chỉ").font(.system(size: 15)).foregroundStyle(Theme.sub)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 53)
        case .found(let places):
            if places.isEmpty { message("Không thấy địa chỉ nào khớp") }
            ForEach(places) { place in
                Button { onPickPlace(place) } label: {
                    row(title: place.title, subtitle: place.subtitle) {
                        Image(systemName: "mappin.and.ellipse").resizable().scaledToFit().foregroundStyle(Theme.mapBlue)
                    }
                }
                .buttonStyle(.plain)
                if place.id != places.last?.id { Divider().overlay(Color.white.opacity(0.1)) }
            }
        case .failed(let text):
            Button(action: onFindAddress) { message("\(text). Bấm để tìm lại") }
                .buttonStyle(.plain)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundStyle(Theme.sub)
            .frame(maxWidth: .infinity, minHeight: 53, alignment: .leading)
            .contentShape(.rect)
    }

    private func row(title: String, subtitle: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 10) {
            icon()
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.sub)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 53)
        .contentShape(.rect)
    }
}
