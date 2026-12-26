import Foundation

/// Tiếng tích và tắc của rơ-le xi nhan, app tự tạo nên không cần file âm thanh.
enum TickSound {
    /// Từ lúc đèn sáng tới lúc đèn tắt, giây.
    static let halfBeat = 0.35
    static let tick = click(pitch: 2300)
    static let tock = click(pitch: 1500)

    /// File WAV 16 bit một kênh: hai tiếng ngân tắt rất nhanh, như lá thép gõ vào nhau.
    private static func click(pitch: Double) -> Data {
        let rate = 44_100, count = rate * 6 / 100
        let samples = (0..<count).map { index -> Int16 in
            let time = Double(index) / Double(rate)
            // Vào từ từ trong nửa phần nghìn giây để loa không nổ lụp bụp.
            let attack = min(time / 0.0005, 1)
            let body = sin(2 * .pi * pitch * time) * exp(-time / 0.006)
            let ring = sin(2 * .pi * pitch * 0.42 * time) * exp(-time / 0.012)
            return Int16((attack * (0.6 * body + 0.35 * ring) * 32_000).rounded())
        }

        var file = Data("RIFF".utf8)
        func add(_ value: some FixedWidthInteger) {
            withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) }
        }
        add(UInt32(36 + count * 2))
        file.append(contentsOf: Data("WAVEfmt ".utf8))
        add(UInt32(16))
        add(UInt16(1))
        add(UInt16(1))
        add(UInt32(rate))
        add(UInt32(rate * 2))
        add(UInt16(2))
        add(UInt16(16))
        file.append(contentsOf: Data("data".utf8))
        add(UInt32(count * 2))
        samples.forEach(add)
        return file
    }
}
