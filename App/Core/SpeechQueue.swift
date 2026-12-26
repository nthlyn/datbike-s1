import Foundation

/// Xếp lượt cho giọng báo rẽ và giọng nhắc tốc độ, để lúc nào cũng chỉ có một câu đang nói.
struct SpeechQueue: Equatable, Sendable {
    struct Line: Equatable, Sendable {
        enum Kind: Sendable {
            /// Phải rẽ ngay, không chờ được: cắt ngang câu đang nói.
            case turnNow
            case turn
            case speed
            /// Nghe thử trong Cài đặt.
            case sample
        }

        let kind: Kind
        let text: String
        let time: Date
    }

    private(set) var current: Line?
    private var waiting: [Line] = []
    private var startedAt = Date.distantPast

    /// Trả về true thì nói câu này ngay, thay cho câu đang nói nếu có.
    mutating func add(_ line: Line) -> Bool {
        // Mỗi loại chỉ chờ một câu. Câu báo rẽ mới tới thì câu báo rẽ cũ hết đúng.
        waiting.removeAll { ($0.kind == .speed) == (line.kind == .speed) }
        // Máy không báo là đã nói xong (có cuộc gọi chen ngang) thì quá 15 giây coi như xong, để không im luôn.
        if let speaking = current, line.time.timeIntervalSince(startedAt) < 15 {
            guard line.kind == .turnNow else {
                waiting.append(line)
                return false
            }
            // Nhắc tốc độ bị cắt ngang thì báo rẽ xong nói lại.
            if speaking.kind == .speed { waiting = [speaking] }
        }
        begin(line)
        return true
    }

    /// Nói xong một câu, lấy câu kế. Câu chờ quá 8 giây thì bỏ vì không còn đúng.
    mutating func next(at now: Date) -> Line? {
        current = nil
        waiting.removeAll { now.timeIntervalSince($0.time) > 8 }
        guard !waiting.isEmpty else { return nil }
        let line = waiting.removeFirst()
        begin(Line(kind: line.kind, text: line.text, time: now))
        return line
    }

    /// Tắt giọng báo rẽ. Trả về true thì phải ngừng câu đang nói.
    mutating func dropTurns() -> Bool {
        waiting.removeAll { $0.kind != .speed }
        return current.map { $0.kind != .speed } ?? false
    }

    private mutating func begin(_ line: Line) {
        current = line
        startedAt = line.time
    }
}
