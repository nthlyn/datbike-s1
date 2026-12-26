import Foundation

/// Một chỗ phải rẽ hoặc phải dừng trên đường đi.
struct Turn: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case left, right
        case slightLeft, slightRight
        case sharpLeft, sharpRight
        case uTurnLeft, uTurnRight
        /// Chỗ đường tách nhánh mà vẫn đi thẳng.
        case straight
        /// `angle`: hướng ra lệch bao nhiêu độ so với hướng vào, âm là bên trái.
        case roundabout(exit: Int?, angle: Double)
        case ferry
        /// Chỗ dừng thứ mấy. Chỗ cuối là nơi đến, còn lại là trạm ghé sạc.
        case stop(Int)
    }

    let kind: Kind
    /// Đường sắp vào. Trống khi bản đồ không ghi tên.
    let street: String
    /// Nằm ở điểm thứ mấy của đường đi.
    let pointIndex: Int
}

extension Turn {
    /// Một bước trong trả lời của Valhalla. Các mã `type`:
    /// https://github.com/valhalla/valhalla/blob/master/docs/docs/api/turn-by-turn/api-reference.md
    struct Maneuver: Decodable {
        let type: Int
        let street_names: [String]?
        let begin_shape_index: Int
        let bearing_before: Double?
        let bearing_after: Double?
        let roundabout_exit_count: Int?
    }

    /// Bỏ những bước không phải làm gì, như đường đổi tên hay đi tiếp.
    /// `offset`: đoạn này bắt đầu từ điểm thứ mấy của cả đường.
    static func list(from maneuvers: [Maneuver], offset: Int, stop: Int) -> [Turn] {
        maneuvers.enumerated().compactMap { index, step in
            var street = step.street_names?.first ?? ""
            let kind: Kind
            switch step.type {
            case 4, 5, 6:
                kind = .stop(stop)
                street = ""
            case 9, 18, 20, 23, 37: kind = .slightRight
            case 10: kind = .right
            case 11: kind = .sharpRight
            case 12: kind = .uTurnRight
            case 13: kind = .uTurnLeft
            case 14: kind = .sharpLeft
            case 15: kind = .left
            case 16, 19, 21, 24, 38: kind = .slightLeft
            case 17, 22, 25: kind = .straight
            case 26:
                // Bước vào vòng xoay ghi tên của vòng xoay, bước ra mới có tên đường cần vào.
                let out = maneuvers.dropFirst(index + 1).first.flatMap { $0.type == 27 ? $0 : nil }
                street = out?.street_names?.first ?? ""
                let turned = (out?.bearing_after ?? step.bearing_after ?? 0) - (step.bearing_before ?? 0)
                kind = .roundabout(exit: step.roundabout_exit_count, angle: remainder(turned, 360))
            case 28:
                kind = .ferry
                street = ""
            default: return nil
            }
            return Turn(kind: kind, street: street, pointIndex: offset + step.begin_shape_index)
        }
    }
}

/// Hình mũi tên của từng kiểu rẽ, trong khung 24 x 24, gốc ở góc trên bên trái.
enum TurnArrow {
    struct Dot: Equatable, Sendable {
        var x, y: Double

        /// Đi tiếp `length` theo hướng `angle` độ: 0 là lên trên, 90 là sang phải.
        func moved(_ length: Double, _ angle: Double) -> Dot {
            Dot(x: x + length * sin(angle * .pi / 180), y: y - length * cos(angle * .pi / 180))
        }
    }

    /// Các nét vẽ. `ring` là vòng xoay, vẽ mờ hơn, và cả hình thì nét mảnh hơn cho khỏi dính nhau.
    /// nil khi kiểu này không vẽ bằng mũi tên.
    static func lines(for kind: Turn.Kind) -> (ring: [Dot], arrow: [[Dot]])? {
        switch kind {
        case .straight: ([], arrow([Dot(x: 12, y: 21.5), Dot(x: 12, y: 3)], heading: 0))
        case .right: ([], bend(from: Dot(x: 6, y: 21), up: 11.5, angle: 90, length: 14.5))
        case .slightRight: ([], bend(from: Dot(x: 8, y: 21.5), up: 8, angle: 45, length: 13))
        case .sharpRight: ([], bend(from: Dot(x: 6, y: 21.5), up: 17, angle: 135, length: 16.5))
        case .uTurnLeft: ([], uTurn)
        case .left: ([], mirrored(.right))
        case .slightLeft: ([], mirrored(.slightRight))
        case .sharpLeft: ([], mirrored(.sharpRight))
        case .uTurnRight: ([], mirrored(.uTurnLeft))
        case .roundabout(_, let angle): roundabout(angle)
        case .ferry, .stop: nil
        }
    }

    private static func arrow(_ body: [Dot], heading: Double, head: Double = 6) -> [[Dot]] {
        let tip = body[body.count - 1]
        return [body, [tip.moved(head, heading - 135), tip, tip.moved(head, heading + 135)]]
    }

    /// Đi lên rồi rẽ, bo tròn chỗ rẽ.
    private static func bend(from start: Dot, up: Double, angle: Double, length: Double) -> [[Dot]] {
        let corner = start.moved(up, 0), round = 4.0
        let a = corner.moved(round, 180), b = corner.moved(round, angle)
        func mix(_ from: Dot, _ to: Dot, _ t: Double) -> Dot {
            Dot(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
        }
        let curve = stride(from: 0.0, through: 1, by: 0.125).map { t in mix(mix(a, corner, t), mix(corner, b, t), t) }
        return arrow([start] + curve + [corner.moved(length, angle)], heading: angle)
    }

    private static var uTurn: [[Dot]] {
        let top = Dot(x: 12, y: 8.5)
        let arc = stride(from: 90.0, through: -90, by: -15).map { top.moved(5.5, $0) }
        return arrow([Dot(x: 17.5, y: 21.5)] + arc + [Dot(x: 6.5, y: 17)], heading: 180)
    }

    /// Xe chạy bên phải nên đi vòng ngược chiều kim đồng hồ: từ dưới qua phải, lên trên, sang trái.
    private static func roundabout(_ angle: Double) -> (ring: [Dot], arrow: [[Dot]]) {
        let center = Dot(x: 12, y: 12), radius = 4.5
        // Quay đầu thì đi gần hết vòng. Vẽ lệch ra một chút cho mũi tên không đè lên đường đi vào.
        let out = angle > 145 ? -145 : max(angle, -145)
        let steps = max(1, Int((180 - out) / 10))
        let arc = (0...steps).map { center.moved(radius, 180 - (180 - out) * Double($0) / Double(steps)) }
        let ring = stride(from: 0.0, through: 360, by: 10).map { center.moved(radius, $0) }
        return (ring, arrow([Dot(x: 12, y: 22.7)] + arc + [center.moved(11, out)], heading: out, head: 4.5))
    }

    private static func mirrored(_ kind: Turn.Kind) -> [[Dot]] {
        (lines(for: kind)?.arrow ?? []).map { $0.map { Dot(x: 24 - $0.x, y: $0.y) } }
    }
}
