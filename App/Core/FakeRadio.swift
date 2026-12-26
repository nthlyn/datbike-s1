#if DEBUG
import Foundation

/// Xe giả để thử cách nối và đọc xe: máy Linux và iPhone giả lập đều không có Bluetooth.
/// Các gói xếp đúng như DuBike mô tả, chưa phải gói thu từ xe thật.
@MainActor
final class FakeRadio: BikeRadio {
    var onFound: (FoundBike) -> Void = { _ in }
    var onValue: (String, Data) -> Void = { _, _ in }
    var onLost: (LinkError) -> Void = { _ in }

    var power: LinkError?
    var nearby = [FoundBike(id: UUID(), name: "DATBIKE-TEST", strength: -58, services: [])]
    var heldByOtherApp: FoundBike?
    var connectError: LinkError?
    /// Mục nào có trong này thì xe từ chối, không có trong `packets` thì xe im lặng.
    var refusals: [BikeChannel: LinkError] = [:]
    var packets: [BikeChannel: Data] = [
        .dashboard: FakeRadio.dashboard(), .battery: FakeRadio.battery, .info: FakeRadio.info, .fault: Data("{}".utf8),
        .lock: Data([0x31]),
    ]
    var missing: Set<BikeChannel> = []
    /// Xe chỉ trả lời sau khi được gửi giờ.
    var needsClock = false

    private(set) var writes: [String] = []
    private(set) var connects = 0
    private(set) var asks: [BikeChannel: Int] = [:]
    private(set) var isConnected = false
    private let replies = Replies()

    init() {}

    /// Cảnh để bấm thử trên iPhone giả lập: mở app với `-xe-gia tot`.
    init(scene: String) {
        switch scene {
        case "doi-dang-nhap": for channel in BikeChannel.allCases { refusals[channel] = .refused(5) }
        case "khong-thay-xe": nearby = [FoundBike(id: UUID(), name: "Tai nghe", strength: -47)]
        default: break
        }
    }

    private static let lockID = "eec8fd7f-0000-4000-8000-000000000000"

    func ready() async throws { if let power { throw power } }
    func alreadyConnected(services: [String]) -> FoundBike? { heldByOtherApp }
    func startScan() { nearby.forEach(onFound) }
    func stopScan() {}

    func connect(to id: FoundBike.ID, seconds: Int?) async throws {
        connects += 1
        if let connectError { throw connectError }
        isConnected = true
    }

    func services() async throws -> [BikeService] {
        let items = BikeChannel.allCases.filter { !missing.contains($0) }.map {
            BikeService.Item(id: $0 == .lock ? Self.lockID : $0.id, canRead: !$0.isPushed, canNotify: $0.isPushed)
        }
        return [
            BikeService(id: DuBike.dashboardService, items: items),
            BikeService(id: DuBike.infoService, items: [
                .init(id: DuBike.beep, canWrite: true), .init(id: DuBike.clock, canWrite: true),
            ]),
        ]
    }

    func subscribe(_ item: String, seconds: Int) async throws { try answer(item) }
    func read(_ item: String, seconds: Int) async throws { try answer(item) }

    func write(_ data: Data, to item: String, seconds: Int) async throws {
        writes.append(item)
        if item == DuBike.clock { needsClock = false }
    }

    func disconnect() {
        isConnected = false
        replies.finishAll(CancellationError())
    }

    func send(_ data: Data, from channel: BikeChannel) {
        onValue(channel == .lock ? Self.lockID : channel.id, data)
    }

    func drop() {
        isConnected = false
        onLost(.lost(nil))
    }

    private func answer(_ item: String) throws {
        guard isConnected, let channel = BikeChannel(id: item) else { throw LinkError.lost(nil) }
        asks[channel, default: 0] += 1
        if let refusal = refusals[channel] { throw refusal }
        guard !needsClock, let packet = packets[channel] else {
            if channel.isPushed { return }
            throw LinkError.timeout(3)
        }
        onValue(item, packet)
    }

    // MARK: Gói mẫu

    static func dashboard(
        percent: UInt8 = 78, state: UInt8 = 2, left: UInt8 = 0, right: UInt8 = 0, voltage: Float = 75.2,
        odometer: Float = 12_480, length: Int = 41
    ) -> Data {
        var packet: [UInt8] = []
        func add(_ value: Float) {
            for shift in [0, 8, 16, 24] { packet.append(UInt8(truncatingIfNeeded: value.bitPattern >> UInt32(shift))) }
        }
        [odometer, 0, -1.5].forEach(add)
        packet += [left, right, 1]
        add(voltage)
        packet.append(percent)
        [33, 41, 38].forEach(add)
        packet += [state, 0, 1, 0, 0]
        add(148)
        return Data(packet.prefix(length))
    }

    static let battery = Data(#"""
        {"voltage":75.2,"current":-1.5,"soc":78,"cellVols":[3.271,3.273,3.270,3.274,3.272,3.271,3.275,3.273,3.278,3.272,3.270,3.271,3.273,3.274,3.272,3.264,3.271,3.273,3.272,3.274,3.270,3.272,3.273],"NTCs":[31.0,32.0,33.0,32.0],"cycles":62,"isCharging":false,"bmsError":0,"currentAh":66.3}
        """#.utf8)
    static let info = Data(#"""
        {"firmware":{"version":"1.15","hash":"ab12cd"},"mainPcb":{"name":"QUANTUM S1","frame":"RP8TEST","vin":"VIN123","odo":12480.4,"state":2,"idleOff":false},"tempMotor":41.0}
        """#.utf8)
}
#endif
