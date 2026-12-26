import Observation

/// Xe trong tab Xe, tab Pin và mục SmartKey. Hiện là xe demo: số cố định, bấm nút chỉ đổi trên màn hình.
/// Các số ở đây không được đưa vào chỉ đường, ghi chuyến hay tính pin còn lại,
/// vì mấy phần đó dùng để đi thật.
@MainActor
@Observable
final class Bike {
    enum Distance: CaseIterable {
        case near, medium, far
    }

    var state = BikeState.connected {
        didSet {
            isCharging = false
            if state != .connected { turnSignal = nil }
            // Đi xa thì xe tắt, cổ thì để nguyên: tự khóa là phần đã bỏ. App ngắt kết nối thì xe vẫn y như cũ.
            if state == .away { turn(on: false) }
            hasLeft = false
        }
    }
    /// Đã rời app từ lúc tạm ngắt.
    @ObservationIgnored private var hasLeft = false
    let reading = DemoBike.reading
    let health = DemoBike.health
    var percent: Int { isCharging ? DemoBike.chargingPercent : reading.percent }
    private(set) var isOn = false {
        didSet { if !isOn { turnSignal = nil } }
    }
    private(set) var isLocked = true
    private(set) var turnSignal: TurnSide? {
        didSet { turnSignalChanged(turnSignal) }
    }

    /// Sạc nhanh không bao giờ tự bật: lần sạc sau luôn bắt đầu ở 900 W.
    var isCharging = false {
        didSet { isFastCharging = false }
    }
    var isFastCharging = false
    var alertsAtTarget = true
    var chargeTarget = Charging.usualTarget

    var hoursToTarget: Double {
        Charging.hours(
            from: percent, to: chargeTarget, watts: isFastCharging ? Charging.fastWatts : Charging.usualWatts)
    }

    // Không cất xuống máy, để sau này nối xe thật không dính mấy lựa chọn lúc bấm thử.
    var turnsOnNearby = true
    var turnsOffFarAway = true
    var distance = Distance.medium
    var recordsTrips = true

    @ObservationIgnored var say: (Toast) -> Void = { _ in }
    @ObservationIgnored var powerChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var turnSignalChanged: (TurnSide?) -> Void = { _ in }

    func togglePower() {
        guard isInReach() else { return }
        turn(on: !isOn)
        if isOn { isLocked = false }
    }

    private func turn(on: Bool) {
        guard isOn != on else { return }
        isOn = on
        powerChanged(on)
    }

    func toggleLock() {
        guard isInReach() else { return }
        guard !isOn else { return say(Toast(text: "Tắt xe trước rồi mới khóa được")) }
        isLocked.toggle()
    }

    /// Xe thật thì gạt ở tay lái, xe demo thì bấm trong khung Xe demo. Xe phải bật thì xi nhan mới sáng.
    func signal(_ side: TurnSide?) {
        if side != nil, !isOn { togglePower() }
        turnSignal = side
    }

    func honk() {
        guard isInReach() else { return }
        say(Toast(text: "Xe demo: hú còi, nháy đèn"))
    }

    func pair() {
        state = .connected
        say(Toast(text: "Đã ghép với xe demo"))
    }

    /// Như xe thật: đang tạm ngắt mà rời app rồi mở lại thì tự nối.
    func setForeground(_ isForeground: Bool) {
        guard state == .paused else { return }
        if !isForeground { hasLeft = true } else if hasLeft { state = .connected }
    }

    private func isInReach() -> Bool {
        if state != .connected {
            say(Toast(text: state == .away ? "Lại gần xe rồi thử lại" : "Nối lại xe rồi thử lại"))
        }
        return state == .connected
    }
}

extension BikeState {
    var label: String {
        switch self {
        case .connected: "Đã nối"
        case .away: "Xe ở xa"
        case .paused: "Tạm ngắt"
        case .disconnected: "Đã ngắt"
        case .unpaired: "Chưa ghép"
        }
    }
}

extension Bike.Distance {
    var label: String {
        switch self {
        case .near: "Gần"
        case .medium: "Vừa"
        case .far: "Xa"
        }
    }
}

extension HistoryPeriod {
    var label: String {
        switch self {
        case .week: "7 ngày"
        case .month: "30 ngày"
        case .all: "Tất cả"
        }
    }
}
