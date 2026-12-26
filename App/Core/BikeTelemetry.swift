import Foundation

/// Những gì xe thật đã báo. Chưa đọc được thì để trống, không điền số thay.
struct BikeTelemetry: Equatable, Sendable {
    // Trạng thái xe theo DuBike: 0 tắt, 1 chờ, 2 đỗ, 3 chạy, 4 sạc, 5 lỗi.
    static let parked = 2
    static let driving = 3
    static let charging = 4

    /// Khối số liệu đồng hồ.
    struct Dashboard: Equatable, Sendable {
        var odometer: Double
        var speed: Double
        var current: Double
        var turn: TurnSide?
        var voltage: Double
        var percent: Int
        /// DuBike gọi là nhiệt độ pin, chỗ khác lại gọi là nhiệt độ mạch cân bằng.
        var balanceTemperature: Double
        var motorTemperature: Double
        var controllerTemperature: Double
        var state: Int
        var fault: Int
        /// Xe đời cũ gửi khối ngắn hơn, không có số này.
        var kilometersLeft: Double?
    }

    /// Mục pin.
    struct Battery: Equatable, Sendable {
        var voltage: Double?
        var current: Double?
        var percent: Double?
        var isCharging: Bool?
        /// mV.
        var cells: [Int] = []
        var sensorTemperatures: [Double] = []
        var cycles: Int?
        var ampHours: Double?
        var fault: Int?
    }

    /// Mục thông tin xe.
    struct Info: Equatable, Sendable {
        var firmware: String?
        var name: String?
        var odometer: Double?
        var state: Int?
        var motorTemperature: Double?
    }

    enum Lock: Equatable, Sendable {
        case unlocked, locked, alarm, armed, other(UInt8)
    }

    var dashboard: Dashboard?
    var battery: Battery?
    var info: Info?
    var lock: Lock?

    var isEmpty: Bool { dashboard == nil && battery == nil && info == nil }

    /// Đồng hồ xe báo số nguyên nên tin trước, không có mới lấy số của mục pin.
    var percent: Int? {
        dashboard?.percent ?? battery?.percent.map { Int($0.rounded()) }
    }
    var voltage: Double? { battery?.voltage ?? dashboard?.voltage }
    var current: Double? { battery?.current ?? dashboard?.current }
    var odometer: Double? { dashboard?.odometer ?? info?.odometer }
    var state: Int? { dashboard?.state ?? info?.state }
    var motorTemperature: Double? { dashboard?.motorTemperature ?? info?.motorTemperature }
    var batteryTemperature: Double? {
        guard let sensors = battery?.sensorTemperatures, !sensors.isEmpty else { return dashboard?.balanceTemperature }
        return sensors.reduce(0, +) / Double(sensors.count)
    }
    /// Đang bật máy hay không. Lúc sạc hoặc báo lỗi thì không đoán.
    var isOn: Bool? {
        switch state {
        case 0, 1: false
        case Self.parked, Self.driving: true
        default: nil
        }
    }
}

/// Xe có trả lời nhưng app không hiểu.
enum PacketError: Error, Equatable {
    case empty
    case tooShort(Int)
    case strange(String)
    case notJSON
    case unknownKeys([String])

    var message: String {
        switch self {
        case .empty: "Xe trả về rỗng"
        case .tooShort(let count): "Chỉ có \(count) byte, DuBike cần ít nhất 33"
        case .strange(let what): "Đọc theo cách DuBike ra số vô lý: \(what)"
        case .notJSON: "Có dữ liệu nhưng không phải JSON như DuBike"
        case .unknownKeys(let keys):
            "JSON khác DuBike, có: \(keys.prefix(8).joined(separator: ", "))"
        }
    }
}

extension BikeTelemetry {
    /// Nhận một gói của xe, trả về câu ngắn để hiện trên màn hình. Gói sai thì giữ nguyên số cũ.
    mutating func take(_ data: Data, from channel: BikeChannel) throws(PacketError) -> String {
        guard !data.isEmpty else { throw .empty }
        switch channel {
        case .dashboard:
            let read = try Dashboard(packet: data)
            dashboard = read
            return "\(read.percent)%, \(Wording.decimal(read.voltage)) V, \(Wording.number(Int(read.odometer))) km"
        case .lock:
            let read = Lock(byte: data[data.startIndex])
            lock = read
            return read.label
        case .battery, .info, .fault:
            return try take(json: data, from: channel)
        }
    }

    /// Như DuBike: nhìn tên trong JSON để biết là gói pin hay gói thông tin xe, không cần biết nó tới từ mục nào.
    private mutating func take(json data: Data, from channel: BikeChannel) throws(PacketError) -> String {
        // Chuỗi của mạch thường có byte 0 ở cuối.
        let text = data.prefix { $0 != 0 }
        guard case .object(let fields)? = try? JSONDecoder().decode(JSONValue.self, from: text) else {
            // Mục mã lỗi DuBike chỉ đọc chứ không hiểu, nên có dữ liệu là được.
            guard channel == .fault else { throw .notJSON }
            return "\(data.count) byte"
        }
        if fields["voltage"] != nil || fields["cellVols"] != nil {
            let read = Battery(fields)
            if let percent = read.percent, !(0...100).contains(percent) { throw .strange("pin \(Wording.decimal(percent))%") }
            battery = read
            return [
                read.percent.map { "\(Wording.decimal($0))%" }, read.voltage.map { "\(Wording.decimal($0)) V" },
                read.cells.isEmpty ? nil : "\(read.cells.count) cell",
            ].compactMap(\.self).joined(separator: ", ")
        }
        if fields["firmware"] != nil || fields["mainPcb"] != nil {
            let read = Info(fields)
            info = read
            return read.firmware.map { "Firmware \($0)" } ?? "Đọc được"
        }
        guard channel == .fault else { throw .unknownKeys(fields.keys.sorted()) }
        return "\(data.count) byte"
    }
}

extension BikeTelemetry.Dashboard {
    /// Khối 41 byte, số thực 4 byte, byte thấp trước.
    init(packet: Data) throws(PacketError) {
        let bytes = [UInt8](packet)
        guard bytes.count >= 33 else { throw .tooShort(bytes.count) }
        func number(_ offset: Int) -> Double {
            let bits = (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[offset + $1]) << (8 * $1) }
            return Double(Float(bitPattern: bits))
        }
        odometer = number(0)
        speed = number(4)
        current = number(8)
        turn = bytes[12] == 1 ? .left : bytes[13] == 1 ? .right : nil
        voltage = number(15)
        percent = Int(bytes[19])
        balanceTemperature = number(20)
        motorTemperature = number(24)
        controllerTemperature = number(28)
        state = Int(bytes[32])
        fault = bytes.count > 33 ? Int(bytes[33]) : 0
        kilometersLeft = bytes.count >= 41 ? number(37) : nil

        // Firmware mới có thể xếp byte khác đi. Số ra vô lý thì báo, không hiện như số thật.
        let checks: [(String, Double, ClosedRange<Double>)] = [
            ("pin %", Double(percent), 0...100), ("điện áp", voltage, 0...120), ("tổng km", odometer, 0...1_000_000),
            ("tốc độ", speed, -1...200), ("dòng điện", current, -500...500), ("nhiệt động cơ", motorTemperature, -40...200),
            ("nhiệt pin", balanceTemperature, -40...200), ("nhiệt bộ điều khiển", controllerTemperature, -40...200),
        ]
        // Số thực hỏng (NaN) cũng rơi vào đây vì không nằm trong khoảng nào.
        let wrong = checks.filter { !$0.2.contains($0.1) }
        guard wrong.isEmpty else {
            throw .strange(wrong.prefix(3).map { "\($0.0) \(Wording.decimal($0.1))" }.joined(separator: ", "))
        }
        if let left = kilometersLeft, !(0...1000).contains(left) { kilometersLeft = nil }
    }
}

extension BikeTelemetry.Lock {
    init(byte: UInt8) {
        self = switch byte {
        case 0x30: .unlocked
        case 0x31: .locked
        case 0x02: .alarm
        case 0x07: .armed
        default: .other(byte)
        }
    }

    var label: String {
        switch self {
        case .unlocked: "Đang mở"
        case .locked: "Đang khóa"
        case .alarm: "Đang hú báo động"
        case .armed: "Đang canh trộm"
        case .other(let byte): "Mã \(byte), DuBike không có"
        }
    }
}

// MARK: JSON

/// Xe gửi số khi thì là số, khi thì là chữ, nên đọc kiểu nào cũng được như DuBike.
private enum JSONValue: Decodable {
    case flag(Bool), number(Double), text(String), list([JSONValue]), object([String: JSONValue]), nothing

    init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let value = try? box.decode(Bool.self) {
            self = .flag(value)
        } else if let value = try? box.decode(Double.self) {
            self = .number(value)
        } else if let value = try? box.decode(String.self) {
            self = .text(value)
        } else if let value = try? box.decode([JSONValue].self) {
            self = .list(value)
        } else if let value = try? box.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .nothing
        }
    }

    var number: Double? {
        let value: Double? = switch self {
        case .number(let value): value
        case .text(let value): Double(value)
        default: nil
        }
        // Chữ "nan" hay số khổng lồ mà đổi sang số nguyên là văng app.
        return value.flatMap { abs($0) < 1e9 ? $0 : nil }
    }

    var flag: Bool? {
        switch self {
        case .flag(let value): value
        case .number(let value): value != 0
        case .text(let value): value == "1" || value.lowercased() == "true"
        default: nil
        }
    }

    var text: String? {
        switch self {
        case .text(let value): value.isEmpty ? nil : value
        case .number(let value): value.formatted(.number.grouping(.never).locale(Locale(identifier: "en_US")))
        default: nil
        }
    }

    var list: [JSONValue]? {
        if case .list(let values) = self { values } else { nil }
    }

    var object: [String: JSONValue]? {
        if case .object(let fields) = self { fields } else { nil }
    }
}

private extension [String: JSONValue] {
    /// Tên đầu tiên có trong JSON. DuBike dò nhiều tên cho cùng một số.
    func first(_ names: String...) -> JSONValue? {
        names.lazy.compactMap { self[$0] }.first
    }
}

private extension BikeTelemetry.Battery {
    init(_ fields: [String: JSONValue]) {
        voltage = fields["voltage"]?.number
        current = fields["current"]?.number
        let charge = fields["soc"]
        percent = charge?.object?.first("percent", "soc", "value")?.number ?? charge?.number
        // Có pin báo 0,85 thay cho 85%.
        if let share = percent, share > 0, share <= 1 { percent = share * 100 }
        isCharging = fields.first("isCharging", "charging")?.flag
        // DuBike coi số này là V. Lỡ xe gửi mV thì số sẽ lớn hơn hẳn.
        cells = fields.first("cellVols", "cellVoltages", "cells")?.list?.compactMap(\.number)
            .map { Int(($0 < 100 ? $0 * 1000 : $0).rounded()) } ?? []
        sensorTemperatures = fields.first("NTCs", "ntcs", "ntcTemps")?.list?.compactMap(\.number) ?? []
        cycles = fields.first("cycles", "chargeCycles")?.number.map { Int($0) }
        ampHours = fields.first("currentAh", "capacityAh")?.number
        fault = fields.first("bmsError", "error")?.number.map { Int($0) }
    }
}

private extension BikeTelemetry.Info {
    init(_ fields: [String: JSONValue]) {
        firmware = fields["firmware"]?.object?["version"]?.text ?? fields["firmware"]?.text
        let board = fields.first("mainPcb", "pcb")?.object ?? [:]
        name = board["name"]?.text ?? fields["name"]?.text
        odometer = board.first("odo", "odometer")?.number
        state = board.first("state", "pcbState")?.number.map { Int($0) }
        motorTemperature = fields.first("motorTemp", "tempMotor")?.number
    }
}
