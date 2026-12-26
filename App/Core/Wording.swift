import Foundation

/// Cách viết km và giờ trên màn hình.
enum Wording {
    private static let vietnamese = Locale(identifier: "vi_VN")
    private static let weekdays = ["Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"]

    /// Dưới 10 km thì lẻ một số, còn lại làm tròn.
    static func kilometers(_ value: Double) -> String {
        if value < 1 { return "\(Int((value * 100).rounded()) * 10) m" }
        let digits = value < 9.95 ? 1 : 0
        return value.formatted(.number.precision(.fractionLength(0...digits)).locale(vietnamese)) + " km"
    }

    static func hours(_ value: Double) -> String {
        let minutes = max(1, Int((value * 60).rounded()))
        let parts = [
            minutes >= 60 ? "\(minutes / 60) giờ" : "",
            minutes % 60 > 0 ? "\(minutes % 60) phút" : "",
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: Chỗ rẽ

    /// Gần thì chẵn 10 m, xa thì chẵn 50 m, cho số đỡ nhảy.
    static func turnDistance(_ kilometersAway: Double) -> String {
        let metres = kilometersAway * 1000
        let step = metres < 300 ? 10.0 : 50
        let rounded = max((metres / step).rounded() * step, 10)
        return rounded < 1000 ? "\(Int(rounded)) m" : kilometers(max(kilometersAway, 1))
    }

    static func turn(_ turn: Turn) -> String {
        let action = switch turn.kind {
        case .left: "Rẽ trái"
        case .right: "Rẽ phải"
        case .slightLeft: "Chếch trái"
        case .slightRight: "Chếch phải"
        case .sharpLeft: "Rẽ gắt bên trái"
        case .sharpRight: "Rẽ gắt bên phải"
        case .uTurnLeft, .uTurnRight: "Quay đầu"
        case .straight: "Đi thẳng"
        case .roundabout(let exit, _): exit.map { "Vòng xoay, lối ra \($0 == 1 ? "đầu tiên" : "thứ \($0)")" } ?? "Vòng xoay"
        case .ferry: "Lên phà"
        case .stop: "Tới nơi"
        }
        return turn.street.isEmpty ? action : "\(action) vào \(turn.street)"
    }

    /// Câu đọc lên. `then` là chỗ rẽ nằm sát ngay sau.
    static func spoken(
        _ call: TurnCaller.Call, _ turn: Turn, kilometers: Double, then: Turn? = nil, isLast: Bool = false
    ) -> String {
        if call == .goOn { return "Đi tiếp \(spokenDistance(kilometers))" }
        var action = Self.turn(Turn(kind: turn.kind, street: spokenStreet(turn.street), pointIndex: turn.pointIndex))
        if case .stop = turn.kind {
            if isLast { return call == .now ? "Tới nơi rồi" : "\(spokenDistance(kilometers)) nữa là tới nơi" }
            action = "Tới trạm sạc"
        }
        guard call == .now else { return "\(spokenDistance(kilometers)) nữa, \(lowercasedFirst(action))" }
        guard let then else { return action }
        // Chỗ sau còn được đọc riêng khi tới lượt, nên ở đây khỏi đọc tên đường.
        return "\(action), rồi \(lowercasedFirst(Self.turn(Turn(kind: then.kind, street: "", pointIndex: 0))))"
    }

    /// Đọc xong thì xe đã chạy thêm một đoạn, nên làm tròn xuống.
    private static func spokenDistance(_ kilometersAway: Double) -> String {
        let metres = kilometersAway * 1000
        if metres >= 1000 { return kilometers(kilometersAway).replacingOccurrences(of: " km", with: " ki lô mét") }
        let step = metres < 100 ? 10.0 : 50
        return "\(Int(max((metres / step).rounded(.down) * step, 10))) mét"
    }

    /// "QL.51" thì máy đọc từng chữ cái, nên đổi thành "quốc lộ 51".
    private static func spokenStreet(_ name: String) -> String {
        let kinds = [
            "QL": "quốc lộ", "ĐT": "đường tỉnh", "TL": "tỉnh lộ", "HL": "hương lộ", "ĐH": "đường huyện", "CT": "cao tốc",
        ]
        guard let kind = kinds[String(name.prefix(2))] else { return name }
        let number = name.dropFirst(2).drop { $0 == "." || $0 == " " }
        return number.first?.isNumber == true ? "\(kind) \(number)" : name
    }

    private static func lowercasedFirst(_ text: String) -> String {
        text.prefix(1).lowercased() + text.dropFirst()
    }

    static func verdict(_ verdict: Battery.Verdict) -> String {
        switch verdict {
        case .enough(let left): "Đủ pin, tới nơi còn khoảng \(rounded(left))"
        case .tight(let left): "Sát pin, tới nơi còn khoảng \(rounded(left))"
        case .short(let missing): "Thiếu pin khoảng \(rounded(missing))"
        }
    }

    /// Pin ước tính lúc đang chạy, và có đủ tới chỗ cần tới không.
    static func batteryLeft(_ gauge: BatteryGauge, needed: Double? = nil, target: String = "tới nơi") -> String {
        let left = "Pin khoảng \(Int(gauge.percent.rounded()))%, "
        let range = rounded(gauge.kilometersLeft)
        if let needed, gauge.kilometersLeft < needed { return left + "chỉ còn \(range), không đủ \(target)" }
        // Trên 60 km/h chưa có số chạy thật nên nói rõ là tạm tính.
        return left + (gauge.isGuess ? "tạm tính còn \(range)" : "còn chạy được \(range)")
    }

    /// Như trên nhưng không nhắc lại số phần trăm, dùng ở chỗ đã có thanh kéo pin.
    static func rangeLeft(_ gauge: BatteryGauge) -> String {
        "\(gauge.isGuess ? "Tạm tính còn chạy được" : "Còn chạy được") khoảng \(rounded(gauge.kilometersLeft))"
    }

    static func speed(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(vietnamese)) + " km/h"
    }

    // MARK: Chuyến đi

    static func tripTitle(_ trip: Trip, calendar: Calendar = .current) -> String {
        let name = trip.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? usualTripTitle(trip, calendar: calendar) : name
    }

    static func usualTripTitle(_ trip: Trip, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: trip.start) {
        case 4..<11: "Chuyến buổi sáng"
        case 11..<13: "Chuyến buổi trưa"
        case 13..<18: "Chuyến buổi chiều"
        case 18..<22: "Chuyến buổi tối"
        default: "Chuyến đêm"
        }
    }

    /// "Chủ Nhật, 13/12/2026", hoặc "12/11 đến 16/11/2026" khi đi nhiều ngày.
    static func tripDay(_ trip: Trip, calendar: Calendar = .current) -> String {
        let start = calendar.dateComponents([.day, .month, .year, .weekday], from: trip.start)
        let end = calendar.dateComponents([.day, .month, .year], from: trip.end ?? trip.start)
        let startDay = "\(start.day ?? 0)/\(start.month ?? 0)", endDay = "\(end.day ?? 0)/\(end.month ?? 0)/\(end.year ?? 0)"
        if calendar.isDate(trip.start, inSameDayAs: trip.end ?? trip.start) {
            return "\(weekdays[(start.weekday ?? 1) - 1]), \(endDay)"
        }
        return "\(startDay)\(start.year == end.year ? "" : "/\(start.year ?? 0)") đến \(endDay)"
    }

    static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", time.hour ?? 0, time.minute ?? 0)
    }

    // MARK: Số của xe

    /// "12.480"
    static func number(_ value: Int) -> String {
        value.formatted(.number.locale(vietnamese))
    }

    /// "75,2", tròn thì "75".
    static func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(vietnamese))
    }

    /// Đồng hồ xe báo dư hay thiếu so với GPS: "+1 km (+1,2%)".
    static func odometerGap(_ odometer: Double, gps: Double) -> String {
        let gap = odometer - gps
        let sign = gap < 0 ? "-" : "+"
        let distance = "\(sign)\(kilometers(abs(gap)))"
        guard gps > 0 else { return distance }
        let share = (abs(gap) / gps * 100).formatted(.number.precision(.fractionLength(0...1)).locale(vietnamese))
        return "\(distance) (\(sign)\(share)%)"
    }

    /// "khoảng 3 giờ 40 phút". Chẵn 10 phút, vì chỉ là tạm tính.
    static func chargingTime(_ value: Double) -> String {
        "khoảng \(hours(max((value * 6).rounded(), 1) / 6))"
    }

    /// Ngày của lần sạc cân bằng: "Thứ Bảy, 2/1".
    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.day, .month, .weekday], from: date)
        return "\(weekdays[(parts.weekday ?? 1) - 1]), \(parts.day ?? 0)/\(parts.month ?? 0)"
    }

    /// 3338 mV thành "3,338 V".
    static func volts(_ millivolts: Int) -> String {
        (Double(millivolts) / 1000).formatted(.number.precision(.fractionLength(3)).locale(vietnamese)) + " V"
    }

    /// Tên cột trong biểu đồ pin: "T7", "26/12" hoặc "Th 12".
    static func column(_ date: Date, in period: HistoryPeriod, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.day, .month, .weekday], from: date)
        return switch period {
        case .week: parts.weekday == 1 ? "CN" : "T\(parts.weekday ?? 0)"
        case .month: "\(parts.day ?? 0)/\(parts.month ?? 0)"
        case .all: "Th \(parts.month ?? 0)"
        }
    }

    // MARK: Chỗ đỗ xe

    /// "Cách 420 m · đỗ lúc 18:20". Chưa biết mình đang ở đâu thì chỉ có phần sau.
    static func parking(_ parking: Parking, from here: GeoPoint?, now: Date = .now, calendar: Calendar = .current) -> String {
        let day = if calendar.isDate(parking.time, inSameDayAs: now) {
            ""
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                  calendar.isDate(parking.time, inSameDayAs: yesterday) {
            "hôm qua "
        } else {
            "\(calendar.component(.day, from: parking.time))/\(calendar.component(.month, from: parking.time)) "
        }
        let time = "đỗ \(day)lúc \(clock(parking.time, calendar: calendar))"
        guard let here else { return time.prefix(1).uppercased() + time.dropFirst() }
        return "Cách \(kilometers(max(here.distance(to: parking.point), 0.01))) · \(time)"
    }

    private static func rounded(_ value: Double) -> String {
        kilometers(max(value.rounded(), 1))
    }
}
