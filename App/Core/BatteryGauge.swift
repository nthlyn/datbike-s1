import Foundation

/// Chạy nhanh hao hơn chạy chậm bao nhiêu.
enum BatteryUse {
    /// Số Lin chạy thật (24/12/2026): 50-60 km/h được khoảng 200 km, 40 km/h khoảng 250 km, trong phố hơn khoảng 10%.
    static let measured: [(speed: Double, fullKilometers: Double)] = [(30, 275), (40, 250), (55, Battery.fullKilometers)]
    /// Nhanh hơn mức này thì chưa có số chạy thật, chỉ kéo dài đường tính ra để ước chừng.
    static let fastestMeasured = 60.0

    /// Một km hao bao nhiêu phần trăm pin. Giữa hai mốc thì nối thẳng.
    static func percentPerKilometer(at speed: Double) -> Double {
        let marks = measured.map { (speed: $0.speed, use: 100 / $0.fullKilometers) }
        guard speed > marks[0].speed else { return marks[0].use }
        let index = marks.indices.dropFirst().first { speed <= marks[$0].speed } ?? marks.count - 1
        let from = marks[index - 1], to = marks[index]
        return from.use + (to.use - from.use) * (speed - from.speed) / (to.speed - from.speed)
    }
}

/// Pin ước tính lúc đang chạy. Người dùng nhập số phần trăm, app trừ dần theo km và tốc độ GPS.
/// Chưa tính đèo dốc, gió và chở nặng.
struct BatteryGauge: Equatable, Sendable {
    private(set) var percent: Double
    /// Mức hao và tốc độ trung bình của vài km vừa chạy, để số km còn lại không nhảy loạn khi dừng đèn đỏ.
    private var use = 100 / Battery.fullKilometers
    private var pace = 0.0

    private static let memory = 3.0

    init(percent: Double) {
        self.percent = min(max(percent, 0), 100)
    }

    mutating func set(percent: Double) {
        self.percent = min(max(percent, 0), 100)
    }

    mutating func ride(kilometers: Double, speed: Double) {
        let now = BatteryUse.percentPerKilometer(at: speed)
        percent = max(0, percent - kilometers * now)
        let share = 1 - exp(-kilometers / Self.memory)
        use += (now - use) * share
        pace += (speed - pace) * share
    }

    /// Chạy tiếp như vài km vừa rồi thì được bao xa nữa.
    var kilometersLeft: Double { percent / use }

    /// Đang chạy nhanh hơn mức đã có số đo.
    var isGuess: Bool { pace > BatteryUse.fastestMeasured }
}
