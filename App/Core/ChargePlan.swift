import Foundation

/// Pin đi được bao xa. Xe chưa nối với app nên phần trăm do người dùng tự kéo.
enum Battery {
    /// Số Lin chạy thật trên quốc lộ ở 50-60 km/h. Chạy 40 km/h được khoảng 250 km, trong phố còn hơn nữa.
    /// Lấy mức thấp nhất để lỡ chạy nhanh vẫn tới được trạm. Đối chiếu nguồn ngoài: docs/PLAN.md, mục Kỹ thuật.
    static let fullKilometers = 200.0
    /// Tới nơi mà còn dưới mức này thì báo sát pin.
    static let reserve = 25.0

    static func kilometers(percent: Int) -> Double {
        fullKilometers * Double(percent) / 100
    }

    enum Verdict: Equatable, Sendable {
        case enough(left: Double)
        case tight(left: Double)
        case short(missing: Double)
    }

    static func verdict(distance: Double, percent: Int) -> Verdict {
        let left = kilometers(percent: percent) - distance
        if left >= reserve { return .enough(left: left) }
        return left >= 0 ? .tight(left: left) : .short(missing: -left)
    }
}

/// Nên ghé sạc ở đâu để tới nơi mà pin vẫn còn dư.
struct ChargePlan: Equatable, Sendable {
    struct Stop: Equatable, Sendable {
        let stationID: Station.ID
        /// Km trên đường tới chỗ rẽ vào trạm.
        let along: Double
        /// Trạm cách đường bao xa.
        let offset: Double
    }

    var stops: [Stop] = []
    /// Đoạn cuối chưa có trạm đã lưu nào đủ gần để ghé, km. 0 là đi trọn được.
    var gap = 0.0

    /// Xa đường hơn mức này thì không tính là tiện ghé.
    static let maximumOffset = 5.0

    /// Các trạm nằm gần đường. Chỉ phụ thuộc đường, nên tính một lần rồi dùng lại khi kéo pin.
    static func candidates(on route: Route, stations: [Station]) -> [Stop] {
        stations
            .map { station in
                let spot = route.nearest(to: station.point)
                return Stop(stationID: station.id, along: spot.along, offset: spot.offset)
            }
            // Ngay chỗ xuất phát hay ngay chỗ tới thì không cần ghé.
            .filter { $0.offset <= maximumOffset && $0.along + $0.offset > 1 && $0.along < route.kilometers - 3 }
            .sorted { $0.along < $1.along }
    }

    /// Ít lần dừng nhất, bằng nhau thì chọn các trạm sát đường hơn. Mỗi lần ghé coi như sạc đầy.
    static func make(distance: Double, percent: Int, candidates: [Stop]) -> ChargePlan {
        let range = Battery.kilometers(percent: percent)
        guard distance > range - Battery.reserve else { return ChargePlan() }

        // Lúc pin đang yếu mà vẫn đòi dư 25 km thì trạm ngay gần cũng bị bỏ qua.
        let firstLeg = range - min(Battery.reserve, range * 0.3)
        let nextLeg = Battery.fullKilometers - Battery.reserve
        // Đường vào trạm không thẳng, tính dư thêm so với chim bay.
        func side(_ stop: Stop) -> Double { stop.offset * 1.4 }

        struct Way { var stops: [Stop]; var detour: Double }
        var ways: [Way?] = Array(repeating: nil, count: candidates.count)
        for (index, stop) in candidates.enumerated() {
            if stop.along + side(stop) <= firstLeg {
                ways[index] = Way(stops: [stop], detour: stop.offset)
            }
            for earlier in 0..<index {
                guard let way = ways[earlier], candidates[earlier].along < stop.along,
                      stop.along - candidates[earlier].along + side(stop) + side(candidates[earlier]) <= nextLeg
                else { continue }
                let next = Way(stops: way.stops + [stop], detour: way.detour + stop.offset)
                if let current = ways[index],
                   (current.stops.count, current.detour) <= (next.stops.count, next.detour) { continue }
                ways[index] = next
            }
        }

        let reached = ways.compactMap(\.self)
        let complete = reached.filter { distance - $0.stops.last!.along + side($0.stops.last!) <= nextLeg }
        if let best = complete.min(by: { ($0.stops.count, $0.detour) < ($1.stops.count, $1.detour) }) {
            return ChargePlan(stops: best.stops)
        }
        // Không đi trọn được thì đưa tới trạm xa nhất, và nói rõ đoạn còn thiếu.
        guard let farthest = reached.max(by: { $0.stops.last!.along < $1.stops.last!.along }) else {
            return ChargePlan(gap: distance)
        }
        return ChargePlan(stops: farthest.stops, gap: distance - farthest.stops.last!.along)
    }
}
