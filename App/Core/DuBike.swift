import Foundation

/// Cách nói chuyện với xe, lấy từ app DuBike: https://github.com/ntlong25/db-ers (đọc ở commit b04a59d).
/// DuBike không ghi đã chạy trên firmware nào, và chưa ai thử trên xe 1.15.
/// DuBike đọc thẳng, không có bước đăng nhập: xe đòi đăng nhập thì cách này không đọc được.
enum DuBike {
    /// Tên xe lúc dò Bluetooth bắt đầu bằng một trong mấy chữ này.
    static let namePrefixes = ["datbike", "quantum", "weaver", "dat"]

    static let dashboardService = "cf6900a7-4520-4a4c-977c-82979e8baccf"
    static let infoService = "d4905f67-8931-4faa-8c61-86ec7490f3c5"
    static let loginService = "10cb0217-ff02-4474-a1ef-6fd88b5bdaea"

    /// Ghi "1" vào đây là xe kêu.
    static let beep = "350d9a82-b3f3-4213-bdda-6403be495f53"
    /// Ghi giờ hiện tại vào đây, DuBike làm việc này mỗi lần nối.
    static let clock = "44e2bde6-9cd5-4159-9d43-a3e3f4e9c737"

    static let beepOn = Data("1".utf8)

    /// Giờ Unix, 4 byte, byte thấp trước.
    static func clockValue(_ date: Date) -> Data {
        let seconds = UInt32(clamping: Int(date.timeIntervalSince1970))
        return Data((0..<4).map { UInt8(truncatingIfNeeded: seconds >> (8 * $0)) })
    }

    /// Bao lâu hỏi xe một lần, tính bằng giây. App ẩn mà xe không chạy thì hỏi thưa cho đỡ hao pin.
    static func pollSeconds(isForeground: Bool, state: Int?) -> Double {
        if isForeground { return 1 }
        return switch state {
        case BikeTelemetry.driving: 5
        case BikeTelemetry.parked: 60
        case BikeTelemetry.charging: 5 * 60
        default: 60 * 60
        }
    }
}

/// Những mục DuBike đọc trên xe.
enum BikeChannel: CaseIterable, Sendable {
    case dashboard, battery, info, fault, lock

    /// Mã của mục. Riêng khóa thì DuBike chỉ biết 8 ký tự đầu.
    var id: String {
        switch self {
        case .dashboard: "6d2eb205-6f9b-4ecf-bb1b-a5fad127c66c"
        case .battery: "84c7be0b-7619-45c1-a503-95f4ff8736ed"
        case .info: "018e6a6f-4bda-7b07-8586-1298248a8d5c"
        case .fault: "460a5bc5-a5f5-4968-b548-dc218935245e"
        case .lock: "eec8fd7f"
        }
    }

    /// Xe tự gửi khi có số mới. Mấy mục còn lại thì app phải hỏi.
    var isPushed: Bool { self == .dashboard || self == .lock }

    init?(id: String) {
        guard let match = Self.allCases.first(where: { id.lowercased().hasPrefix($0.id) }) else { return nil }
        self = match
    }
}
