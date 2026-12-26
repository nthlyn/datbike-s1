import Foundation

/// Phần Bluetooth của máy, tách riêng để thử được cách nối xe mà không cần iPhone và xe thật.
@MainActor
protocol BikeRadio: AnyObject {
    /// Thấy một thiết bị lúc đang dò. Một thiết bị có thể được báo nhiều lần.
    var onFound: (FoundBike) -> Void { get set }
    /// Xe gửi một gói, do app hỏi hoặc do xe tự gửi.
    var onValue: (_ item: String, _ data: Data) -> Void { get set }
    /// Đang nối mà rớt.
    var onLost: (LinkError) -> Void { get set }

    /// Chờ tới khi Bluetooth dùng được.
    func ready() async throws
    /// Xe đã nối sẵn với iPhone, do app khác đang giữ. Xe như vậy có thể không dò ra nữa.
    func alreadyConnected(services: [String]) -> FoundBike?
    func startScan()
    func stopScan()
    /// Không có `seconds` thì chờ tới khi xe lại gần.
    func connect(to id: FoundBike.ID, seconds: Int?) async throws
    func services() async throws -> [BikeService]
    func subscribe(_ item: String, seconds: Int) async throws
    /// Số đọc được đi qua `onValue`.
    func read(_ item: String, seconds: Int) async throws
    func write(_ data: Data, to item: String, seconds: Int) async throws
    /// Thôi nối. Việc nào đang chờ thì dừng luôn.
    func disconnect()
}

/// Thiết bị thấy được lúc dò.
struct FoundBike: Identifiable, Equatable, Sendable {
    let id: UUID
    var name = ""
    /// Sóng mạnh yếu, dBm. Càng gần 0 càng gần.
    var strength: Int?
    var services: [String] = []

    /// Cách DuBike nhận ra xe: tên quen, hoặc có báo dịch vụ của xe.
    var looksLikeBike: Bool {
        DuBike.namePrefixes.contains { name.lowercased().hasPrefix($0) }
            || services.contains { [DuBike.dashboardService, DuBike.infoService].contains($0.lowercased()) }
    }
}

struct BikeService: Equatable, Sendable {
    struct Item: Equatable, Sendable {
        let id: String
        var canRead = false
        var canNotify = false
        var canWrite = false
    }

    let id: String
    var items: [Item]
}

enum LinkError: Error, Equatable {
    case bluetoothOff, notAllowed, unsupported
    case notFound(others: Int)
    case timeout(Int)
    case lost(String?)
    /// Xe từ chối, kèm mã lỗi của chuẩn Bluetooth (ATT).
    case refused(Int)
    case other(String)

    var message: String {
        switch self {
        case .bluetoothOff: "Bluetooth của iPhone đang tắt"
        case .notAllowed: "App chưa được dùng Bluetooth. Mở Cài đặt của iPhone, vào Dat Bike S1, bật Bluetooth"
        case .unsupported: "Máy này không có Bluetooth"
        case .notFound(let others): "Dò 15 giây không thấy xe, chỉ thấy \(others) thiết bị khác"
        case .timeout(let seconds): "Chờ \(seconds) giây không thấy trả lời"
        case .lost(let reason): "Xe ngắt kết nối" + (reason.map { " (\($0))" } ?? "")
        // 5: chưa xác thực, 8: chưa được phép, 12: khóa mã hóa ngắn, 15: chưa mã hóa.
        case .refused(let code) where [5, 8, 12, 15].contains(code):
            "Xe đòi đăng nhập hoặc ghép đôi mới cho đọc (lỗi \(code)). DuBike không có bước này"
        case .refused(let code) where code == 2: "Xe không cho đọc mục này (lỗi 2)"
        case .refused(let code): "Xe từ chối (lỗi \(code))"
        case .other(let text): text
        }
    }
}

/// Các việc đang chờ Bluetooth trả lời. Mỗi việc có tên riêng, trả lời trễ thì bỏ qua.
@MainActor
final class Replies {
    private var waiting: [String: CheckedContinuation<Void, any Error>] = [:]
    private var timers: [String: Task<Void, Never>] = [:]

    func wait(for name: String, seconds: Int?, start: () -> Void) async throws {
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { continuation in
            finish(name, CancellationError())
            waiting[name] = continuation
            if let seconds {
                timers[name] = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(seconds))
                    if !Task.isCancelled { self?.finish(name, LinkError.timeout(seconds)) }
                }
            }
            start()
        }
    }

    func finish(_ name: String, _ error: (any Error)? = nil) {
        timers.removeValue(forKey: name)?.cancel()
        guard let continuation = waiting.removeValue(forKey: name) else { return }
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }

    func finishAll(_ error: any Error) {
        for name in Array(waiting.keys) { finish(name, error) }
    }
}
