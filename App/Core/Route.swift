import Foundation

struct GeoPoint: Equatable, Sendable {
    var latitude: Double
    var longitude: Double

    /// Khoảng cách chim bay, km.
    func distance(to other: GeoPoint) -> Double {
        let toRadians = Double.pi / 180
        let dLat = (other.latitude - latitude) * toRadians
        let dLng = (other.longitude - longitude) * toRadians
        let a = pow(sin(dLat / 2), 2)
            + cos(latitude * toRadians) * cos(other.latitude * toRadians) * pow(sin(dLng / 2), 2)
        return 2 * 6371 * asin(min(1, sqrt(a)))
    }
}

extension Station {
    var point: GeoPoint { GeoPoint(latitude: latitude, longitude: longitude) }
}

/// Một đường đi đã có sẵn từng điểm để vẽ và đo.
struct Route: Equatable, Sendable {
    /// Một đoạn giữa hai chỗ dừng.
    struct Leg: Equatable, Sendable {
        let kilometers: Double
        let hours: Double
    }

    /// Chỗ gần nhất trên đường: cách đường bao xa, và nằm ở km thứ mấy.
    struct Spot: Equatable, Sendable {
        let offset: Double
        let along: Double
    }

    let points: [GeoPoint]
    let legs: [Leg]
    let usesMotorway: Bool
    let usesFerry: Bool
    /// Các chỗ rẽ và chỗ dừng, theo thứ tự đi.
    let turns: [Turn]
    /// Km tính từ đầu đường tới từng điểm, đã chỉnh cho khớp tổng km của máy chủ.
    private let along: [Double]

    init(
        points: [GeoPoint], legs: [Leg], usesMotorway: Bool = false, usesFerry: Bool = false, turns: [Turn] = []
    ) {
        self.points = points
        self.legs = legs
        self.usesMotorway = usesMotorway
        self.usesFerry = usesFerry
        self.turns = turns.filter { points.indices.contains($0.pointIndex) }
        var sums = [0.0]
        for (a, b) in zip(points, points.dropFirst()) { sums.append(sums.last! + a.distance(to: b)) }
        let total = legs.reduce(0) { $0 + $1.kilometers }
        let drawn = sums.last!
        along = drawn > 0 ? sums.map { $0 * total / drawn } : sums
    }

    var kilometers: Double { legs.reduce(0) { $0 + $1.kilometers } }
    var hours: Double { legs.reduce(0) { $0 + $1.hours } }

    /// Km từ đầu đường tới chỗ dừng thứ `index`.
    func kilometers(toStop index: Int) -> Double {
        legs.prefix(index + 1).reduce(0) { $0 + $1.kilometers }
    }

    /// `after`: bỏ qua phần đường đã đi.
    func nearest(to point: GeoPoint, after start: Double = 0) -> Spot {
        // Trải phẳng quanh điểm đang xét: chỉ cần đúng ở gần đường, mà ở gần thì sai số không đáng kể.
        let kmPerLat = 111.19
        let kmPerLng = kmPerLat * cos(point.latitude * .pi / 180)
        var best = Spot(offset: .infinity, along: 0)
        for index in points.indices.dropLast() where along[index + 1] >= start {
            let ax = (points[index].longitude - point.longitude) * kmPerLng
            let ay = (points[index].latitude - point.latitude) * kmPerLat
            let bx = (points[index + 1].longitude - point.longitude) * kmPerLng
            let by = (points[index + 1].latitude - point.latitude) * kmPerLat
            let dx = bx - ax, dy = by - ay
            let length = dx * dx + dy * dy
            let share = length > 0 ? min(max(-(ax * dx + ay * dy) / length, 0), 1) : 0
            let offset = hypot(ax + share * dx, ay + share * dy)
            let position = along[index] + share * (along[index + 1] - along[index])
            // Vào trạm rồi quay ra cùng một đường thì hai lượt nằm chồng nhau: ưu tiên lượt đi trước,
            // trừ khi lượt sau gần hơn hẳn 30 m.
            if offset < best.offset - (position - best.along > 0.2 ? 0.03 : 0) {
                best = Spot(offset: offset, along: position)
            }
        }
        return best
    }

    /// Chỗ rẽ sắp tới và còn bao nhiêu km.
    func nextTurn(from position: Double) -> (turn: Turn, kilometers: Double)? {
        nextTurns(from: position, count: 1).first
    }

    func nextTurns(from position: Double, count: Int) -> [(turn: Turn, kilometers: Double)] {
        turns.lazy.filter { along[$0.pointIndex] > position - Self.passed }.prefix(count)
            .map { ($0, max(0, along[$0.pointIndex] - position)) }
    }

    /// Qua khỏi 15 m mới chuyển sang chỗ kế, để dừng đèn đỏ ngay ngã tư thì vẫn còn thấy phải rẽ đâu.
    static let passed = 0.015

    /// Chỗ rẽ kế tiếp, nếu nó nằm trong vòng 150 m sau `turn`: rẽ xong mới báo thì không kịp.
    func turn(rightAfter turn: Turn) -> Turn? {
        turns.first { $0.pointIndex > turn.pointIndex }
            .flatMap { along[$0.pointIndex] - along[turn.pointIndex] <= 0.15 ? $0 : nil }
    }

    /// Giờ chạy còn lại khi đang ở km `position`.
    func hoursLeft(from position: Double) -> Double {
        var start = 0.0, left = 0.0
        for leg in legs {
            let end = start + leg.kilometers
            if end > position, leg.kilometers > 0 {
                left += leg.hours * (end - max(start, position)) / leg.kilometers
            }
            start = end
        }
        return left
    }
}
