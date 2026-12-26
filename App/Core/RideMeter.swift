import Foundation

/// Một lần GPS báo vị trí.
struct Fix: Equatable, Sendable {
    var time: Date
    var point: GeoPoint
    /// Sai số ngang, mét. Số âm là vị trí không dùng được.
    var accuracy: Double
    /// Tốc độ GPS đo được, km/h. nil khi máy không đo được hoặc đo không chắc.
    var speed: Double?
    /// Hướng đang chạy, độ tính từ hướng bắc. nil khi đứng yên hoặc không đo được.
    var course: Double?
}

/// Cộng km, giờ chạy và tốc độ từ các lần GPS báo, bỏ những lần nhảy bậy.
struct RideMeter: Equatable, Sendable {
    /// Đoạn vừa đi thêm.
    struct Step: Equatable, Sendable {
        let kilometers: Double
        let hours: Double
        let speed: Double
    }

    private(set) var kilometers = 0.0
    /// Chỉ tính lúc xe lăn bánh.
    private(set) var hours = 0.0
    private(set) var topSpeed = 0.0
    /// Tốc độ lúc này, km/h.
    private(set) var speed = 0.0

    private var last: Fix?

    var averageSpeed: Double { hours > 0 ? kilometers / hours : 0 }

    static let worstAccuracy = 50.0
    private static let fastestBelievable = 160.0
    private static let standing = 3.0

    static func isUsable(_ fix: Fix) -> Bool {
        fix.accuracy >= 0 && fix.accuracy <= worstAccuracy
    }

    mutating func add(_ fix: Fix) -> Step? {
        guard Self.isUsable(fix) else { return nil }
        guard let last else {
            self.last = fix
            speed = fix.speed ?? 0
            return nil
        }
        let elapsed = fix.time.timeIntervalSince(last.time) / 3600
        guard elapsed > 0 else { return nil }
        let moved = last.point.distance(to: fix.point)
        let implied = moved / elapsed
        guard implied <= Self.fastestBelievable else { return nil }

        // Đứng yên mà GPS trôi vài mét: giữ nguyên chỗ cũ, chỉ dời đồng hồ.
        let drift = max(fix.accuracy, 15) / 1000
        if moved < drift, (fix.speed ?? implied) < Self.standing {
            self.last?.time = fix.time
            speed = 0
            return nil
        }
        self.last = fix
        let before = speed
        speed = fix.speed ?? implied
        // Lấy số nhỏ hơn trong hai lần liền nhau, để một lần GPS đo vọt lên không thành kỷ lục.
        topSpeed = max(topSpeed, min(before, speed))

        // Mất sóng lâu rồi bắt lại thì tốc độ của cả đoạn đáng tin hơn tốc độ đúng lúc này.
        let isLongGap = elapsed * 3600 > 10
        let step = Step(
            kilometers: moved, hours: isLongGap && implied < Self.standing ? 0 : elapsed,
            speed: isLongGap ? implied : speed)
        kilometers += step.kilometers
        hours += step.hours
        return step
    }
}
