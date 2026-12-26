import CoreLocation
import Observation

/// GPS lúc đang chạy. Chạy cả khi tắt màn hình, dùng chung cho ghi chuyến và chỉ đường:
/// trừ pin dần theo km và tốc độ, nhắc khi quá tốc độ, nhớ chỗ đỗ xe.
@MainActor
@Observable
final class RideTracker: NSObject {
    enum Reason {
        case recording, directions
        /// Đi bộ ra chỗ đỗ xe: xe đứng yên nên không trừ pin, không nhắc tốc độ, không đổi chỗ đỗ.
        case walking
    }

    private(set) var battery: BatteryGauge {
        didSet { UserDefaults.standard.set(battery.percent, forKey: "pin-hien-co") }
    }
    /// Chỗ xe đỗ sau lần chạy gần nhất.
    private(set) var parking: Parking? {
        didSet { UserDefaults.standard.set(parking?.saved, forKey: "cho-do-xe") }
    }
    let speaker: Speaker
    let warning: SpeedWarning

    private let manager = CLLocationManager()
    /// Giữ GPS chạy tiếp khi tắt màn hình. Phải tạo lúc app đang mở:
    /// https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background
    @ObservationIgnored private var backgroundSession: CLBackgroundActivitySession?
    @ObservationIgnored private var listeners: [Reason: (Fix) -> Void] = [:]
    @ObservationIgnored private var meter = RideMeter()
    @ObservationIgnored private var parkingFinder = ParkingFinder()

    override init() {
        let saved = UserDefaults.standard.object(forKey: "pin-hien-co") as? Double
        battery = BatteryGauge(percent: saved ?? 100)
        parking = Parking(saved: UserDefaults.standard.array(forKey: "cho-do-xe") as? [Double])
        let speaker = Speaker()
        self.speaker = speaker
        warning = SpeedWarning(speaker: speaker)
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.pausesLocationUpdatesAutomatically = false
    }

    /// Phần trăm pin người dùng nhập. Lúc đang chạy thì app tự trừ dần, thấy lệch thì kéo lại cho đúng.
    var percent: Int {
        get { Int(battery.percent.rounded()) }
        set { battery.set(percent: Double(newValue)) }
    }

    /// Tốc độ GPS lúc này, km/h.
    var speed: Double { meter.speed }

    /// Hỏi quyền nếu chưa hỏi. Trả về false khi đã bị từ chối.
    func requestPermission() -> Bool {
        let status = manager.authorizationStatus
        if status == .notDetermined { manager.requestWhenInUseAuthorization() }
        return status != .denied && status != .restricted
    }

    func start(_ reason: Reason, onFix: @escaping (Fix) -> Void) {
        let wasIdle = listeners.isEmpty
        listeners[reason] = onFix
        guard wasIdle else { return }
        meter = RideMeter()
        parkingFinder = ParkingFinder()
        warning.reset()
        manager.activityType = reason == .walking ? .fitness : .automotiveNavigation
        backgroundSession = CLBackgroundActivitySession()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    /// Trả về true khi vừa lưu được chỗ đỗ xe.
    @discardableResult
    func stop(_ reason: Reason) -> Bool {
        guard listeners.removeValue(forKey: reason) != nil else { return false }
        if listeners.isEmpty { turnOffGPS() }
        guard let spot = parkingFinder.spot else { return false }
        parking = spot
        return true
    }

    /// App bị tắt giữa chuyến: lấy điểm cuối đã lưu được.
    func recoverParking(_ last: Parking) {
        if last.time > parking?.time ?? .distantPast { parking = last }
    }

    private func turnOffGPS() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        backgroundSession?.invalidate()
        backgroundSession = nil
    }

    private func received(_ location: CLLocation) {
        let fix = Fix(location)
        let step = meter.add(fix)
        if listeners[.walking] == nil {
            if let step { battery.ride(kilometers: step.kilometers, speed: step.speed) }
            if RideMeter.isUsable(fix) { warning.check(speed: meter.speed, at: fix.time) }
            parkingFinder.add(fix, speed: meter.speed)
        }
        for listener in listeners.values { listener(fix) }
    }
}

extension RideTracker: @preconcurrency CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        locations.forEach(received)
    }

    /// Mất sóng tạm thời thì GPS tự bắt lại. Bị rút quyền giữa chừng thì chuyến vẫn giữ phần đã ghi.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}

extension Fix {
    init(_ location: CLLocation) {
        let isSpeedKnown = location.speed >= 0 && (0...2).contains(location.speedAccuracy)
        self.init(
            time: location.timestamp, point: GeoPoint(location.coordinate), accuracy: location.horizontalAccuracy,
            speed: isSpeedKnown ? location.speed * 3.6 : nil,
            course: location.course >= 0 && location.speed > 3 ? location.course : nil)
    }
}
