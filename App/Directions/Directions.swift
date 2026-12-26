import CoreLocation
import Observation

/// Chỉ đường tới một chỗ: hỏi đường, tính pin, chọn trạm ghé, rồi theo dõi lúc đang chạy.
@MainActor
@Observable
final class Directions {
    struct Destination: Equatable {
        let title: String
        let point: GeoPoint
        /// nil khi tới một địa chỉ tìm được, không phải trạm đã lưu.
        let stationID: Station.ID?
    }

    enum Phase: Equatable {
        case locating, asking, ready
        case failed(String)
    }

    /// Trạm cần ghé và còn bao nhiêu km thì tới.
    struct Stop: Identifiable {
        let station: Station
        let kilometers: Double
        var id: Station.ID { station.id }
    }

    /// Vẽ lại đường cho đi qua các trạm cần ghé.
    enum Redraw { case done, asking, failed }

    /// Đang ở đâu trên đường, chỉ có lúc đang chạy.
    struct Progress: Equatable {
        var position = 0.0
        var kilometersLeft: Double
        var hoursLeft: Double
        var hasArrived = false
        /// Đi lệch đường, đang hỏi đường mới.
        var isOffRoute = false
    }

    private(set) var destination: Destination?
    private(set) var phase = Phase.locating
    private(set) var plan = ChargePlan()
    /// Đường đang vẽ trên bản đồ. Đi thẳng, hoặc đi qua các trạm trong `routeStops`.
    private(set) var route: Route? {
        didSet { if !isRiding { prepareVoice() } }
    }
    private(set) var routeStops: [Station.ID] = []
    private(set) var redraw = Redraw.done
    private(set) var progress: Progress?
    /// Đi bộ ra chỗ đỗ xe: không tính pin, không ghé trạm.
    private(set) var isOnFoot = false

    let tracker: RideTracker

    /// Đọc chỗ rẽ thành tiếng. Tắt cái này thì nhắc quá tốc độ vẫn nói.
    var isVoiceOn = UserDefaults.standard.object(forKey: "doc-chi-dan") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isVoiceOn, forKey: "doc-chi-dan")
            if !isVoiceOn { return tracker.speaker.dropTurns() }
            // Mở lại thì đọc luôn chỗ rẽ sắp tới.
            caller = TurnCaller(isOnFoot: isOnFoot)
            callTurn()
        }
    }

    /// Pin hiện có, người dùng tự kéo.
    var percent: Int {
        get { tracker.percent }
        set {
            guard newValue != tracker.percent else { return }
            tracker.percent = newValue
            replan()
        }
    }

    @ObservationIgnored private var stations: [Station] = []
    @ObservationIgnored private var direct: Route?
    @ObservationIgnored private var candidates: [ChargePlan.Stop] = []
    @ObservationIgnored private var routesByStops: [[Station.ID]: Route] = [:]
    @ObservationIgnored private var start: GeoPoint?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var updatesOffRoute = 0
    @ObservationIgnored private var caller = TurnCaller()
    @ObservationIgnored private var lastReroute: (time: Date, point: GeoPoint)?

    var isActive: Bool { destination != nil }
    var isRiding: Bool { progress != nil }

    init(tracker: RideTracker) {
        self.tracker = tracker
    }

    // MARK: Xem đường trước khi đi

    func begin(to destination: Destination, stations: [Station] = [], onFoot: Bool = false) {
        close()
        self.destination = destination
        isOnFoot = onFoot
        // Đích là trạm thì không tính nó là chỗ ghé.
        self.stations = stations.filter { $0.id != destination.stationID }
        phase = .locating
        work = Task {
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, phase == .locating else { return }
            phase = .failed("Chưa bắt được vị trí, thử lại ở chỗ thoáng hơn")
        }
    }

    func close() {
        work?.cancel()
        tracker.stop(isOnFoot ? .walking : .directions)
        tracker.speaker.dropTurns()
        destination = nil
        plan = ChargePlan()
        route = nil
        routeStops = []
        redraw = .done
        progress = nil
        direct = nil
        candidates = []
        routesByStops = [:]
        start = nil
    }

    func locationChanged(_ location: CLLocation) {
        guard phase == .locating, let destination else { return }
        let point = GeoPoint(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        start = point
        ask(from: point, to: destination.point)
    }

    private func ask(from start: GeoPoint, to end: GeoPoint) {
        phase = .asking
        work?.cancel()
        work = Task {
            do {
                let route = try await MapServers.route(through: [start, end], onFoot: isOnFoot)
                guard !Task.isCancelled else { return }
                direct = route
                self.route = route
                routesByStops[[]] = route
                candidates = ChargePlan.candidates(on: route, stations: stations)
                phase = .ready
                replan()
                settle()
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed(Self.text(for: error))
            }
        }
    }

    private func replan() {
        guard let direct, !isOnFoot else { return }
        plan = ChargePlan.make(distance: direct.kilometers, percent: percent, candidates: candidates)
    }

    /// Số pin đã chốt: vẽ lại đường cho đi qua đúng các trạm cần ghé.
    func settle() {
        guard phase == .ready, !isRiding, let start, let destination else { return }
        // Đang ghi chuyến thì số pin tự giảm, không phải do kéo tay.
        replan()
        let wanted = plan.stops.map(\.stationID)
        work?.cancel()
        redraw = .done
        guard wanted != routeStops else { return }
        if let known = routesByStops[wanted] {
            route = known
            routeStops = wanted
            return
        }
        redraw = .asking
        work = Task {
            let route = try? await MapServers.route(through: [start] + points(of: wanted) + [destination.point])
            guard !Task.isCancelled else { return }
            // Hỏi không được thì giữ đường cũ. Danh sách trạm ghé vẫn đúng, chỉ là đường chưa rẽ vào trạm.
            guard let route else {
                redraw = .failed
                return
            }
            redraw = .done
            routesByStops[wanted] = route
            self.route = route
            routeStops = wanted
        }
    }

    var verdict: Battery.Verdict? {
        direct.map { Battery.verdict(distance: $0.kilometers, percent: percent) }
    }

    /// Các trạm cần ghé, km tính từ chỗ xuất phát.
    var stops: [Stop] {
        let exact = routeStops == plan.stops.map(\.stationID)
        return plan.stops.enumerated().compactMap { index, stop in
            guard let station = stations.first(where: { $0.id == stop.stationID }) else { return nil }
            let kilometers = exact ? route?.kilometers(toStop: index) : nil
            return Stop(station: station, kilometers: kilometers ?? stop.along)
        }
    }

    private func points(of ids: [Station.ID]) -> [GeoPoint] {
        ids.compactMap { id in stations.first { $0.id == id }?.point }
    }

    // MARK: Đang chạy

    func ride() {
        guard let route else { return }
        work?.cancel()
        updatesOffRoute = 0
        lastReroute = nil
        progress = Progress(kilometersLeft: route.kilometers, hoursLeft: route.hours)
        tracker.start(isOnFoot ? .walking : .directions) { [weak self] fix in
            if RideMeter.isUsable(fix) { self?.follow(fix) }
        }
        caller = TurnCaller(isOnFoot: isOnFoot)
        callTurn()
    }

    /// Trạm sắp ghé, km tính từ chỗ đang đứng.
    var nextStop: Stop? {
        guard let progress, let route else { return nil }
        for (index, id) in routeStops.enumerated() {
            let left = route.kilometers(toStop: index) - progress.position
            if left > 0.1, let station = stations.first(where: { $0.id == id }) {
                return Stop(station: station, kilometers: left)
            }
        }
        return nil
    }

    /// Chỗ rẽ sắp tới. nil khi đã tới nơi, hoặc máy chủ không gửi chỉ dẫn.
    var nextTurn: (turn: Turn, kilometers: Double)? {
        guard let progress, !progress.hasArrived else { return nil }
        return route?.nextTurn(from: progress.position)
    }

    /// "Rẽ phải vào Lê Lợi", hoặc tên trạm sắp ghé, tên nơi đến.
    func text(for turn: Turn) -> String {
        guard case .stop(let index) = turn.kind else { return Wording.turn(turn) }
        guard routeStops.indices.contains(index) else {
            return isOnFoot ? "Tới chỗ xe đỗ" : "Tới \(destination?.title ?? "nơi")"
        }
        return "Ghé sạc: \(stations.first { $0.id == routeStops[index] }?.title ?? "")"
    }

    private func follow(_ fix: Fix) {
        guard let route, let destination, var progress else { return }
        let point = fix.point, before = progress
        let spot = route.nearest(to: point, after: progress.position - 0.05)
        if spot.offset <= 0.08 {
            updatesOffRoute = 0
            progress.position = max(progress.position, spot.along)
            progress.kilometersLeft = max(0, route.kilometers - progress.position)
            progress.hoursLeft = route.hoursLeft(from: progress.position)
        } else {
            updatesOffRoute += 1
        }
        let near = isOnFoot ? 0.02 : 0.05
        progress.hasArrived = progress.kilometersLeft < near || point.distance(to: destination.point) < near
        progress.isOffRoute = updatesOffRoute >= 3 && !progress.hasArrived
        self.progress = progress
        if progress.hasArrived {
            if !before.hasArrived { say(Self.arrived, as: .turn) }
        } else if progress.isOffRoute {
            if !before.isOffRoute { say(Self.offRoute, as: .turn) }
            reroute(from: fix)
        } else {
            callTurn()
        }
    }

    /// Tới lúc thì đọc chỗ rẽ sắp tới.
    private func callTurn() {
        guard isVoiceOn, let route, let next = nextTurn else { return }
        if let call = caller.call(next.turn, kilometers: next.kilometers, speed: tracker.speed) {
            say(words(call, next.turn, kilometers: next.kilometers, on: route), as: call == .now ? .turnNow : .turn)
        }
        prepareVoice()
    }

    /// Tạo tiếng trước cho vài chỗ rẽ sắp tới. Đang xem đường mà chưa đi thì tạo sẵn các câu lúc bắt đầu.
    private func prepareVoice() {
        guard isVoiceOn, let route else { return }
        let caller = isRiding ? caller : TurnCaller(isOnFoot: isOnFoot)
        let calls = caller.upcoming(route.nextTurns(from: progress?.position ?? 0, count: 3), speed: tracker.speed)
        tracker.speaker.prepare(
            calls.map { words($0.call, $0.turn, kilometers: $0.kilometers, on: route) } + [Self.offRoute, Self.arrived],
            for: .turn)
    }

    private static let arrived = "Tới nơi rồi", offRoute = "Đi lệch đường, đang tìm đường lại"

    private func words(_ call: TurnCaller.Call, _ turn: Turn, kilometers: Double, on route: Route) -> String {
        Wording.spoken(
            call, turn, kilometers: kilometers, then: route.turn(rightAfter: turn), isLast: turn == route.turns.last)
    }

    private func say(_ text: String, as kind: SpeechQueue.Line.Kind) {
        if isVoiceOn { tracker.speaker.say(text, as: kind) }
    }

    /// Đi lệch đường thì hỏi đường mới, giữ các trạm chưa ghé.
    /// Cách lần hỏi trước ít nhất 20 giây và 100 m, để đứng yên trong hẻm sâu thì không hỏi hoài.
    private func reroute(from fix: Fix) {
        guard let destination, let route, let position = progress?.position else { return }
        let point = fix.point
        if let last = lastReroute, Date.now.timeIntervalSince(last.time) < 20 || last.point.distance(to: point) < 0.1 {
            return
        }
        lastReroute = (.now, point)
        let ahead = routeStops.enumerated()
            .filter { route.kilometers(toStop: $0.offset) - position > 0.1 }
            .map(\.element)
        work?.cancel()
        work = Task {
            let next = try? await MapServers.route(
                through: [point] + points(of: ahead) + [destination.point], onFoot: isOnFoot, heading: fix.course)
            guard !Task.isCancelled, isRiding, let next else { return }
            self.route = next
            routeStops = ahead
            updatesOffRoute = 0
            progress = Progress(kilometersLeft: next.kilometers, hoursLeft: next.hours)
            caller = TurnCaller(isOnFoot: isOnFoot)
            callTurn()
        }
    }

    static func text(for error: any Error) -> String {
        (error as? RouteReply.Problem ?? .server).text
    }
}
