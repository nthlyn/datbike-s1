import Foundation

/// Chỗ xe đang đỗ.
struct Parking: Equatable, Sendable {
    let point: GeoPoint
    let time: Date

    /// Bốn số này cất trong UserDefaults, cùng chỗ với số pin.
    var saved: [Double] { [point.latitude, point.longitude, time.timeIntervalSince1970] }

    init(point: GeoPoint, time: Date) {
        self.point = point
        self.time = time
    }

    init?(saved: [Double]?) {
        guard let saved, saved.count == 3 else { return nil }
        self.init(
            point: GeoPoint(latitude: saved[0], longitude: saved[1]), time: Date(timeIntervalSince1970: saved[2]))
    }
}

/// Đoán xe đỗ chỗ nào: chỗ đứng yên đầu tiên sau lần chạy cuối.
/// Không lấy chỗ bấm kết thúc, vì hay vào quán rồi mới nhớ bấm.
struct ParkingFinder: Equatable, Sendable {
    /// Đi bộ không tới tốc độ này, km/h.
    private static let riding = 10.0
    private static let standing = 3.0
    /// Đứng yên chừng này giây thì coi là đã dựng xe. Dừng đèn đỏ cũng vậy, nhưng chạy tiếp thì tính lại.
    private static let secondsToPark = 15.0

    private var hasRidden = false
    private var parked: Parking?
    /// Chỗ cuối cùng còn bắt được GPS, ví dụ trước khi chạy xuống hầm.
    private var latest: Parking?
    private var stoppedAt: Date?

    /// nil khi chưa chạy xe, chỉ mở app xem thử.
    var spot: Parking? { hasRidden ? parked ?? latest : nil }

    /// `speed`: km/h, đã lọc trôi GPS.
    mutating func add(_ fix: Fix, speed: Double) {
        guard RideMeter.isUsable(fix) else { return }
        latest = Parking(point: fix.point, time: fix.time)
        if speed >= Self.riding {
            hasRidden = true
            parked = nil
        }
        guard parked == nil else { return }
        guard speed < Self.standing else {
            stoppedAt = nil
            return
        }
        let start = stoppedAt ?? fix.time
        stoppedAt = start
        if fix.time.timeIntervalSince(start) >= Self.secondsToPark { parked = Parking(point: fix.point, time: start) }
    }
}
