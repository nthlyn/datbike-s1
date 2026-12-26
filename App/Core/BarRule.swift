/// Kéo trang tới đâu thì ẩn thanh tab, tới đâu thì hiện lại.
struct BarRule {
    /// Chỗ đang đứng trong trang.
    struct Spot: Equatable, Sendable {
        /// Đã kéo xuống bao nhiêu, 0 là đầu trang.
        var offset: Double
        /// Kéo xuống được nhiều nhất bao nhiêu, 0 là trang vừa một màn hình.
        var end: Double
    }

    /// Kéo quá chừng này mới tính, để tay hơi rung thì thanh không chớp.
    private static let slack = 12.0
    private static let edge = 8.0

    private var last = 0.0
    /// Chỗ vừa đổi hướng kéo.
    private var turn = 0.0

    /// Trả về true là ẩn, false là hiện, nil là để nguyên.
    mutating func moved(to spot: Spot) -> Bool? {
        defer { last = spot.offset }
        guard spot.offset > Self.edge, spot.offset < spot.end - Self.edge else {
            turn = spot.offset
            return false
        }
        if (spot.offset - last) * (last - turn) < 0 { turn = last }
        // Gần đáy thì khỏi ẩn, vì tới đáy là phải hiện lại liền.
        if spot.offset - turn > Self.slack, spot.end - spot.offset > 40 { return true }
        return turn - spot.offset > Self.slack ? false : nil
    }
}
