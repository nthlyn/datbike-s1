import Foundation

/// Xe đang ở đâu so với điện thoại.
enum BikeState: Sendable {
    case connected, away
    /// Tạm nhả xe cho máy khác, và ngắt hẳn.
    case paused, disconnected
    case unpaired
}

/// Đèn xi nhan bên nào.
enum TurnSide: Sendable {
    case left, right
}

/// Những số xe báo về, đủ cho tab Xe và tab Pin.
struct BikeReading: Equatable, Sendable {
    var percent: Int
    /// Độ C.
    var motorTemperature: Int
    var batteryTemperature: Int
    /// Đồng hồ km của xe.
    var odometer: Int
    /// Điện áp từng cell pin, mV.
    var cells: [Int]
}

/// Một cột trong biểu đồ của tab Pin: một ngày, hoặc cả tháng khi xem tất cả.
struct BatteryDay: Equatable, Sendable {
    let date: Date
    let percent: Int
    let kilometers: Int
}

struct BatteryHistory: Equatable, Sendable {
    /// Cũ nhất trước.
    let days: [BatteryDay]
    let charges: Int
    let usualPlace: String

    var kilometers: Int { days.reduce(0) { $0 + $1.kilometers } }
}

enum HistoryPeriod: CaseIterable, Sendable {
    case week, month, all
}
