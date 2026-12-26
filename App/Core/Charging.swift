import Foundation

/// Sạc tới mức nào thì mất chừng bao lâu. Chỉ là tạm tính: chưa có số đo lúc sạc trên xe thật.
enum Charging {
    static let usualWatts = 900
    static let fastWatts = 1800
    /// Dừng chân dọc đường thì 50% là đủ, ở nhà thì 80%, cân bằng cell thì 100%.
    static let targets = [50, 60, 70, 80, 90, 100]
    static let usualTarget = 80

    /// 72 V x 85 Ah, theo https://dat.bike/huong-dan-su-dung-xe-quantum/
    private static let batteryWattHours = 72.0 * 85
    /// Giả định 10% điện hao lúc sạc, chưa có nguồn.
    private static let efficiency = 0.9

    static func hours(from percent: Int, to target: Int, watts: Int) -> Double {
        Double(max(target - percent, 0)) / 100 * batteryWattHours / (Double(watts) * efficiency)
    }
}

/// Pin còn khỏe không.
struct BatteryHealth: Equatable, Sendable {
    /// Dung lượng còn lại so với lúc mới, %.
    var capacity: Int
    /// Số lần sạc đầy quy đổi.
    var cycles: Int

    /// Hãng lấy mốc còn 80% dung lượng là hết tuổi thọ thiết kế: https://dat.bike/huong-dan-su-dung-xe-quantum/
    /// Độ lệch cell bao nhiêu là xấu thì chưa có nguồn, nên không chấm.
    var isGood: Bool { capacity >= 80 }
}

/// Lịch nhắc sạc đầy để pin tự cân bằng các cell.
struct BalancePlan: Equatable, Sendable {
    static let choices = [1, 2, 3, 4]
    /// Sách hướng dẫn của hãng: ít nhất mỗi tuần một lần, sạc tới 100% rồi cắm thêm tối thiểu 1 giờ.
    /// https://dat.bike/huong-dan-su-dung-xe-quantum/
    static let usualWeeks = 1
    /// Nhắc buổi tối, để kịp cắm sạc qua đêm.
    private static let hour = 19

    var weeks: Int
    var last: Date

    /// Kỳ kế tiếp tính từ lần sạc gần nhất. Quá ngày mà chưa sạc thì vẫn là ngày đó.
    func due(calendar: Calendar = .current) -> Date {
        date(after: 1, calendar: calendar)
    }

    func isDue(at now: Date, calendar: Calendar = .current) -> Bool {
        now >= calendar.startOfDay(for: due(calendar: calendar))
    }

    /// Các lần cần báo sắp tới. Quên bấm đã sạc thì kỳ sau vẫn được nhắc.
    func alerts(after now: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        Array((1...).lazy.map { date(after: $0, calendar: calendar) }.filter { $0 > now }.prefix(count))
    }

    private func date(after periods: Int, calendar: Calendar) -> Date {
        let day = calendar.date(byAdding: .day, value: periods * weeks * 7, to: last) ?? last
        return calendar.date(bySettingHour: Self.hour, minute: 0, second: 0, of: day) ?? day
    }
}
