import Foundation

/// Khi nào thì nhắc quá tốc độ. Nhắc một lần, giảm xuống rồi vượt lại mới nhắc tiếp; cứ chạy quá hoài thì mỗi phút nhắc lại.
struct SpeedAlarm: Equatable, Sendable {
    static let limits = [40, 50, 60, 70, 80]
    static let usualLimit = 70

    private var updatesOver = 0
    private var isArmed = true
    private var lastWarning: Date?

    mutating func shouldWarn(speed: Double, limit: Int, at time: Date) -> Bool {
        let limit = Double(limit)
        if speed < limit - 3 { isArmed = true }
        guard speed > limit else {
            updatesOver = 0
            return false
        }
        // Một lần GPS đo vọt lên thì chưa tính.
        updatesOver += 1
        guard updatesOver >= 2 else { return false }
        let isDue = lastWarning.map { time.timeIntervalSince($0) >= 60 } ?? true
        guard isArmed || isDue else { return false }
        isArmed = false
        lastWarning = time
        return true
    }
}
