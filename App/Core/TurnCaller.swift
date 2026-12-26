import Foundation

/// Lúc nào thì đọc chỗ rẽ. Mỗi chỗ đọc hai lần: báo trước một đoạn, rồi báo ngay trước khi rẽ.
/// Chạy càng nhanh thì đọc càng sớm.
struct TurnCaller: Equatable, Sendable {
    enum Call: Equatable, Sendable {
        /// Vừa rẽ xong mà chỗ kế còn xa: "Đi tiếp 4 ki lô mét".
        case goOn
        /// "300 mét nữa, rẽ phải vào Lê Lợi".
        case ahead
        /// "Rẽ phải vào Lê Lợi".
        case now
    }

    /// Đi bộ thì tới sát mới báo, chứ còn 45 m là phải nửa phút nữa mới tới.
    private let isOnFoot: Bool

    private enum Stage { case waiting, ahead, now }
    private var place: Int?
    private var stage = Stage.waiting
    /// Lúc bắt đầu đã nói khi còn cách bao nhiêu mét.
    private var saidAt = Double.infinity

    init(isOnFoot: Bool = false) {
        self.isOnFoot = isOnFoot
    }

    /// `speed`: km/h. Gọi mỗi lần có vị trí mới, với chỗ rẽ sắp tới.
    mutating func call(_ turn: Turn, kilometers: Double, speed: Double) -> Call? {
        let metres = kilometers * 1000
        // Đang đứng chờ đèn thì lát nữa cũng chạy, nên tính ít nhất 20 km/h.
        let perSecond = max(speed, isOnFoot ? 4 : 20) / 3.6
        var nowAt = isOnFoot ? 20 : min(max(perSecond * 7, 45), 150)
        if !isOnFoot, case .stop = turn.kind { nowAt = 50 }
        let aheadAt = isOnFoot ? 80 : min(max(perSecond * 25, 200), 600)

        if turn.pointIndex != place {
            let isStart = place == nil
            place = turn.pointIndex
            stage = .waiting
            saidAt = .infinity
            // Mới bấm bắt đầu, mới có đường mới hay mới mở lại giọng đọc thì nói luôn, dù còn xa.
            if isStart, metres > nowAt {
                saidAt = metres
                return .ahead
            }
            if metres > aheadAt { return metres >= 2000 ? .goOn : nil }
        }
        if stage != .now, metres <= nowAt {
            stage = .now
            return .now
        }
        // Lúc bắt đầu vừa nói rồi thì đợi gần hơn hẳn mới nhắc lại.
        if stage == .waiting, metres <= min(aheadAt, saidAt / 1.5) {
            stage = .ahead
            // Sát quá thì bỏ câu báo trước, để chưa đọc xong đã phải đọc câu báo rẽ.
            return metres > nowAt + perSecond * (isOnFoot ? 15 : 5) ? .ahead : nil
        }
        return nil
    }

    /// Đoán các câu sắp đọc nếu cứ chạy đều như lúc này, để tạo tiếng trước.
    /// `turns`: các chỗ rẽ sắp tới, km tính từ chỗ đang đứng.
    func upcoming(
        _ turns: [(turn: Turn, kilometers: Double)], speed: Double
    ) -> [(call: Call, turn: Turn, kilometers: Double)] {
        var caller = self, position = 0.0
        var calls: [(call: Call, turn: Turn, kilometers: Double)] = []
        let second = max(speed, isOnFoot ? 4 : 20) / 3600
        for next in turns {
            while position < next.kilometers {
                let left = next.kilometers - position
                let call = caller.call(next.turn, kilometers: left, speed: speed)
                if let call { calls.append((call, next.turn, left)) }
                if call == .now { break }
                // Còn xa hơn 700 m thì chưa có gì để báo, nhảy tới cho nhanh.
                position += max(second, left - 0.7)
            }
            position = next.kilometers + Route.passed
        }
        return calls
    }
}
