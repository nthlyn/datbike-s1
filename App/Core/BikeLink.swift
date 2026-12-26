import Foundation
import Observation

/// Các bước từ lúc bấm nối tới lúc có số, để hỏng ở đâu thì thấy ngay ở đó.
enum LinkStep: CaseIterable, Sendable {
    case bluetooth, find, connect, services, dashboard, battery, info, fault, lock

    init(_ channel: BikeChannel) {
        self = switch channel {
        case .dashboard: .dashboard
        case .battery: .battery
        case .info: .info
        case .fault: .fault
        case .lock: .lock
        }
    }

    var label: String {
        switch self {
        case .bluetooth: "Bluetooth"
        case .find: "Tìm xe"
        case .connect: "Nối"
        case .services: "Dịch vụ của xe"
        case .dashboard: "Đồng hồ"
        case .battery: "Pin"
        case .info: "Thông tin xe"
        case .fault: "Mã lỗi"
        case .lock: "Khóa"
        }
    }
}

/// Nối với xe thật và đọc số, theo cách của app DuBike. Không điều khiển gì, trừ nút Tìm xe.
@MainActor
@Observable
final class BikeLink {
    enum Phase: Equatable {
        /// Chưa bấm nối, app đang hiện xe demo.
        case off
        case working
        /// Thấy nhiều xe, chờ chọn.
        case choosing
        case live
        /// Xe đã quen nhưng đang ở xa.
        case waiting
        /// Nhả xe cho máy khác nối. Mở lại app là tự nối.
        case paused
        case failed
    }

    enum Mark: Equatable {
        case running, done(String), failed(String)
    }

    private(set) var phase = Phase.off
    /// Bước chưa tới thì không có ở đây.
    private(set) var marks: [LinkStep: Mark] = [:]
    /// Rớt kết nối thì vẫn giữ số cuối cùng, `lastHeard` cho biết số đó từ lúc nào.
    private(set) var telemetry = BikeTelemetry()
    private(set) var lastHeard: Date?
    /// Để tự chọn xe: nhiều xe giống nhau, hoặc không cái nào có tên giống xe.
    private(set) var choices: [FoundBike] = []
    /// Xe đã đọc được lần trước, mở app là tự nối lại.
    private(set) var saved: FoundBike?

    var isOn: Bool { phase != .off }
    var canHonk: Bool { phase == .live && beepItem != nil }

    @ObservationIgnored var say: (String) -> Void = { _ in }
    @ObservationIgnored var powerChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var turnChanged: (TurnSide?) -> Void = { _ in }

    @ObservationIgnored private let radio: any BikeRadio
    @ObservationIgnored private let store: UserDefaults
    /// Một giây dài bao lâu. Chỉ bài thử mới đổi, cho khỏi phải chờ.
    @ObservationIgnored private let second: Duration

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var nap: Task<Void, any Error>?
    @ObservationIgnored private var isForeground = true
    /// Đã rời app từ lúc tạm ngắt.
    @ObservationIgnored private var hasLeft = false
    @ObservationIgnored private var lost: LinkError?
    @ObservationIgnored private var found: [FoundBike.ID: FoundBike] = [:]
    @ObservationIgnored private var services: [BikeService] = []
    @ObservationIgnored private var items: [BikeChannel: BikeService.Item] = [:]
    private var beepItem: String?
    /// Mục nào đã có gói hiểu được trong lần nối này.
    @ObservationIgnored private var heard: Set<BikeChannel> = []
    /// Mục bị xe từ chối thì nghỉ thêm mấy lượt mới hỏi lại, kẻo iPhone hiện bảng ghép đôi liên tục.
    @ObservationIgnored private var restingTurns: [BikeChannel: Int] = [:]
    @ObservationIgnored private var wasOn: Bool?
    @ObservationIgnored private var raw: [BikeChannel: Data] = [:]
    @ObservationIgnored private var log: [(time: Date, text: String)] = []

    init(radio: any BikeRadio, store: UserDefaults = .standard, second: Duration = .seconds(1)) {
        self.radio = radio
        self.store = store
        self.second = second
        if let id = store.string(forKey: Key.id).flatMap(UUID.init) {
            saved = FoundBike(id: id, name: store.string(forKey: Key.name) ?? "")
        }
        radio.onFound = { [weak self] in self?.found[$0.id] = $0 }
        radio.onValue = { [weak self] in self?.receive($1, from: $0) }
        radio.onLost = { [weak self] in
            self?.lost = $0
            self?.nap?.cancel()
        }
    }

    // MARK: Các nút

    /// Mở app thì tự nối lại xe đã đọc được lần trước.
    func resume() {
        if store.bool(forKey: Key.isWanted), saved != nil { start() }
    }

    func start(with bike: FoundBike? = nil) {
        task?.cancel()
        radio.disconnect()
        store.set(true, forKey: Key.isWanted)
        marks = [:]
        choices = []
        phase = .working
        lost = nil
        note("Bắt đầu nối")
        task = Task { await run(bike) }
    }

    /// Nhả xe ra nhưng vẫn giữ số cuối cùng trên màn hình.
    func pause() {
        task?.cancel()
        task = nil
        radio.disconnect()
        settle()
        marks = marks.filter { $0.value != .running }
        choices = []
        hasLeft = false
        phase = .paused
        note("Tạm ngắt")
    }

    /// Thôi nối, quay về xe demo. Mở lại app cũng không tự nối.
    func stop() {
        task?.cancel()
        task = nil
        radio.disconnect()
        store.set(false, forKey: Key.isWanted)
        settle()
        telemetry = BikeTelemetry()
        lastHeard = nil
        marks = [:]
        choices = []
        phase = .off
    }

    /// Quên xe đã lưu. Ghép đôi trong Bluetooth của iPhone thì app không xóa được.
    func forget() {
        stop()
        save(nil)
    }

    /// Quên xe đã lưu rồi dò lại từ đầu.
    func searchAgain() {
        save(nil)
        start()
    }

    func honk() async {
        guard canHonk, let beepItem else { return }
        do {
            try await radio.write(DuBike.beepOn, to: beepItem, seconds: 5)
            note("Tìm xe: xe nhận lệnh")
            say("Xe đã nhận lệnh kêu")
        } catch {
            note("Tìm xe: \(Self.message(error))")
            say("Chưa kêu được: \(Self.message(error))")
        }
    }

    func setForeground(_ isForeground: Bool) {
        self.isForeground = isForeground
        if isForeground { nap?.cancel() }
        guard phase == .paused else { return }
        if !isForeground { hasLeft = true } else if hasLeft { start() }
    }

    // MARK: Nối

    private func run(_ chosen: FoundBike?) async {
        var bike = chosen
        var retries = 0
        var hasBeenLive = false
        while !Task.isCancelled {
            heard = []
            do {
                try await perform(.bluetooth) {
                    try await radio.ready()
                    return "Đang bật"
                }
                if bike == nil { bike = try await find() }
                guard let bike else {
                    phase = .choosing
                    return
                }
                try await open(bike, isPatient: hasBeenLive || bike.id == saved?.id)
                hasBeenLive = true
                try await listen()
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                note("Dừng: \(Self.message(error))")
                if let step = LinkStep.allCases.first(where: { marks[$0] == .running }) {
                    marks[step] = .failed(Self.message(error))
                }
                radio.disconnect()
                settle()
                lost = nil
                // Như DuBike: đã từng nối được thì tự nối lại, tối đa 5 lần, lần sau chờ lâu hơn lần trước.
                retries = heard.isEmpty ? retries + 1 : 1
                guard hasBeenLive, retries <= 5 else {
                    phase = .failed
                    return
                }
                phase = .waiting
                do { try await rest(Double(retries - 1) * 5) } catch { return }
            }
        }
    }

    /// Trả về nil khi thấy nhiều xe, phải để người dùng chọn.
    private func find() async throws -> FoundBike? {
        marks[.find] = .running
        if let saved {
            mark(.find, .done("Xe đã lưu \(saved.name)"))
            return saved
        }
        if let bike = radio.alreadyConnected(services: [DuBike.dashboardService, DuBike.infoService]) {
            mark(.find, .done("\(bike.label), đang nối sẵn qua app khác"))
            return bike
        }
        found = [:]
        radio.startScan()
        defer { radio.stopScan() }
        // Thấy xe rồi vẫn nán lại một chút, lỡ gần đó có xe Dat Bike khác.
        var linger = 6
        for _ in 0..<60 where linger > 0 {
            try await rest(0.25)
            if found.values.contains(where: \.looksLikeBike) { linger -= 1 }
        }
        let nearest = found.values.sorted { ($0.strength ?? -200) > ($1.strength ?? -200) }
        let bikes = nearest.filter(\.looksLikeBike)
        if bikes.count > 1 {
            choices = bikes
            mark(.find, .done("Thấy \(bikes.count) xe"))
            return nil
        }
        guard let bike = bikes.first else {
            choices = Array(nearest.filter { !$0.name.isEmpty }.prefix(6))
            let error = LinkError.notFound(others: found.count)
            mark(.find, .failed(error.message))
            throw error
        }
        mark(.find, .done(bike.label))
        return bike
    }

    private func open(_ bike: FoundBike, isPatient: Bool) async throws {
        phase = isPatient ? .waiting : .working
        if marks[.find] == nil { mark(.find, .done(bike.label)) }
        try await perform(.connect) {
            try await rest(0.3)
            try await radio.connect(to: bike.id, seconds: isPatient ? nil : 15)
            return "Đã nối"
        }
        phase = .working
        try await perform(.services) {
            services = try await radio.services()
            let all = services.flatMap(\.items)
            items = [:]
            for channel in BikeChannel.allCases {
                items[channel] = all.first { BikeChannel(id: $0.id) == channel }
            }
            beepItem = all.first { $0.id == DuBike.beep }?.id
            guard !items.isEmpty else {
                throw LinkError.other("Thấy \(services.count) dịch vụ nhưng không có mục nào của DuBike")
            }
            return "\(items.count)/\(BikeChannel.allCases.count) mục của DuBike"
        }
        save(FoundBike(id: bike.id, name: bike.name))
        // Từ đây chỉ hiện số của lần nối này, để số cũ không bị tưởng là số đang đọc.
        telemetry = BikeTelemetry()
        restingTurns = [:]
        phase = .live
    }

    // MARK: Đọc

    /// Chỉ dừng khi rớt kết nối hoặc bị hủy.
    private func listen() async throws {
        for channel in BikeChannel.allCases {
            mark(LinkStep(channel), items[channel] == nil ? .failed("Xe không có mục này") : .running)
        }
        for channel in BikeChannel.allCases where channel.isPushed {
            guard let item = items[channel], item.canNotify else { continue }
            try await ask(channel) { try await radio.subscribe(item.id, seconds: 10) }
        }
        // Lần đầu chờ lâu hơn, lỡ iPhone hiện bảng hỏi ghép đôi.
        try await poll(seconds: 10)
        if heard.isEmpty { try await rest(3) }
        // DuBike gửi giờ cho xe trước khi đọc. App này đọc trước, không ra gì mới gửi rồi đọc lại.
        if heard.isEmpty, let clock = services.flatMap(\.items).first(where: { $0.id == DuBike.clock }) {
            do {
                try await radio.write(DuBike.clockValue(.now), to: clock.id, seconds: 5)
                note("Gửi giờ cho xe: xe nhận")
            } catch {
                try stopIfOver(error)
                note("Gửi giờ cho xe: \(Self.message(error))")
            }
            try await poll(seconds: 10)
            try await rest(3)
        }
        for channel in BikeChannel.allCases where marks[LinkStep(channel)] == .running {
            mark(LinkStep(channel), .failed("Đã đăng ký nhận nhưng xe chưa gửi gì"))
        }
        while true {
            try await rest(DuBike.pollSeconds(isForeground: isForeground, state: telemetry.state))
            try await poll(seconds: 3)
        }
    }

    private func poll(seconds: Int) async throws {
        for channel in BikeChannel.allCases {
            guard let item = items[channel], !channel.isPushed || !heard.contains(channel) else { continue }
            if let turns = restingTurns[channel], turns > 0 {
                restingTurns[channel] = turns - 1
                continue
            }
            if item.canRead {
                try await ask(channel) { try await radio.read(item.id, seconds: seconds) }
                try await rest(0.1)
            } else if !item.canNotify {
                mark(LinkStep(channel), .failed("Xe không cho đọc mục này"))
            }
        }
    }

    /// Một mục hỏng thì ghi lại rồi đọc tiếp mục khác, chỉ dừng hẳn khi rớt kết nối.
    private func ask(_ channel: BikeChannel, _ work: () async throws -> Void) async throws {
        if let lost { throw lost }
        do {
            try await work()
        } catch {
            try stopIfOver(error)
            if case .refused? = error as? LinkError { restingTurns[channel] = 9 }
            mark(LinkStep(channel), .failed(Self.message(error)))
        }
    }

    private func stopIfOver(_ error: any Error) throws {
        if let lost { throw lost }
        if Task.isCancelled || error is CancellationError { throw CancellationError() }
    }

    private func receive(_ data: Data, from item: String) {
        guard phase == .live, let channel = BikeChannel(id: item) else { return }
        raw[channel] = data
        let turn = telemetry.dashboard?.turn
        do {
            let summary = try telemetry.take(data, from: channel)
            heard.insert(channel)
            lastHeard = .now
            mark(LinkStep(channel), .done(summary))
        } catch {
            mark(LinkStep(channel), .failed(error.message))
        }
        if telemetry.dashboard?.turn != turn { turnChanged(telemetry.dashboard?.turn) }
        if let isOn = telemetry.isOn {
            // Lần đọc đầu chỉ để biết, chưa phải xe vừa bật hay vừa tắt.
            if let wasOn, wasOn != isOn { powerChanged(isOn) }
            wasOn = isOn
        }
    }

    /// Hết nối thì xi nhan không còn đáng tin, và lần nối sau không so bật tắt với lần này.
    private func settle() {
        if telemetry.dashboard?.turn != nil {
            telemetry.dashboard?.turn = nil
            turnChanged(nil)
        }
        wasOn = nil
        beepItem = nil
    }

    // MARK: Phần chung

    private enum Key {
        static let isWanted = "xe-that-dang-dung"
        static let id = "xe-that-ma"
        static let name = "xe-that-ten"
    }

    private func save(_ bike: FoundBike?) {
        saved = bike
        store.set(bike?.id.uuidString, forKey: Key.id)
        store.set(bike?.name, forKey: Key.name)
    }

    private func perform(_ step: LinkStep, _ work: () async throws -> String) async throws {
        marks[step] = .running
        do {
            mark(step, .done(try await work()))
        } catch {
            if !(error is CancellationError) { mark(step, .failed(Self.message(error))) }
            throw error
        }
    }

    /// Nghỉ một lúc. Rớt kết nối hay app mở lại thì dậy sớm.
    private func rest(_ seconds: Double) async throws {
        let nap = Task { [second] in try await Task.sleep(for: second * seconds) }
        self.nap = nap
        await withTaskCancellationHandler { _ = await nap.result } onCancel: { nap.cancel() }
        try Task.checkCancellation()
        if let lost { throw lost }
    }

    private func mark(_ step: LinkStep, _ mark: Mark) {
        let before = marks[step]
        guard before != mark else { return }
        marks[step] = mark
        switch (before, mark) {
        case (_, .failed(let text)): note("\(step.label): \(text)")
        case (.done, .done): break
        case (_, .done(let text)): note("\(step.label): \(text)")
        default: break
        }
    }

    private func note(_ text: String) {
        log.append((.now, text))
        if log.count > 300 { log.removeFirst(100) }
    }

    private static func message(_ error: any Error) -> String {
        (error as? LinkError)?.message ?? error.localizedDescription
    }
}

// MARK: Bản ghi để gửi cho Claude

extension BikeLink {
    func report(app: String, phone: String, calendar: Calendar = .current) -> String {
        var lines = ["Đọc xe theo DuBike, app \(app), \(phone)", ""]
        for step in LinkStep.allCases {
            let result = switch marks[step] {
            case .done(let text): "được, \(text)"
            case .failed(let text): "HỎNG, \(text)"
            case .running: "đang chờ"
            case nil: "chưa tới"
            }
            lines.append("\(step.label): \(result)")
        }
        lines += ["", "Gói cuối của từng mục"]
        for channel in BikeChannel.allCases {
            guard let data = raw[channel] else { continue }
            lines.append("\(LinkStep(channel).label) (\(data.count) byte): \(Self.readable(data))")
        }
        lines += ["", "Dịch vụ của xe"]
        for service in services {
            lines.append(service.id)
            for item in service.items {
                let abilities = [item.canRead ? "đọc" : nil, item.canNotify ? "tự gửi" : nil, item.canWrite ? "ghi" : nil]
                lines.append("  \(item.id) \(abilities.compactMap(\.self).joined(separator: ", "))")
            }
        }
        lines += ["", "Nhật ký"]
        for entry in log {
            let seconds = calendar.component(.second, from: entry.time)
            lines.append("\(Wording.clock(entry.time, calendar: calendar)):\(seconds < 10 ? "0" : "")\(seconds) \(entry.text)")
        }
        return lines.joined(separator: "\n")
    }

    /// JSON thì để nguyên chữ, giấu số khung số máy. Còn lại ghi dạng hex.
    private static func readable(_ data: Data) -> String {
        let text = String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
        guard text.first == "{" || text.first == "[" else {
            return data.map { String(format: "%02x", $0) }.joined(separator: " ")
        }
        return text.replacing(/(?i)("(?:vin|frame|serial)"\s*:\s*)("[^"]*"|\d+)/) { "\($0.1)\"(giấu)\"" }
    }
}

extension FoundBike {
    var label: String {
        [name.isEmpty ? "Không tên" : name, strength.map { "sóng \($0) dBm" }].compactMap(\.self).joined(separator: ", ")
    }
}
