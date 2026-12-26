import Foundation

/// Giọng Quỳnh Như của KorvaTTS, chạy ngay trong máy: https://huggingface.co/dogenthq/KorvaTTS
/// Các bước theo mã mẫu: https://github.com/supertone-inc/supertonic/blob/main/swift/Sources/Helper.swift
final class VoiceModel {
    enum Problem: Error {
        case strangeLength
        /// Đang có câu gấp hơn nên bỏ dở câu này.
        case interrupted
    }

    static let sampleRate = 44_100.0
    /// Các số của mô hình, xem onnx/tts.json: mỗi khung là 512 x 6 mẫu, 24 x 6 kênh.
    private static let frame = 3072, channels = 144

    private let duration, encoder, estimator, vocoder: OnnxModel
    /// Mã của từng ký tự, -1 là mô hình không biết ký tự đó.
    private let indexer: [Int64]
    private let timbre, rhythm: Tensor

    init(folder: URL) throws {
        // iPhone có hai nhân mạnh.
        let runtime = try OnnxModel.Runtime(threads: 2)
        func open(_ name: String) throws -> OnnxModel { try OnnxModel(folder.appending(path: name), on: runtime) }
        duration = try open("duration_predictor.onnx")
        encoder = try open("text_encoder.onnx")
        estimator = try open("vector_estimator.onnx")
        vocoder = try open("vocoder.onnx")
        indexer = try JSONDecoder().decode(
            [Int64].self, from: Data(contentsOf: folder.appending(path: "unicode_indexer.json")))
        let style = try JSONDecoder().decode(Style.self, from: Data(contentsOf: folder.appending(path: "quynh_nhu.json")))
        timbre = try style.style_ttl.value
        rhythm = try style.style_dp.value
    }

    /// `steps`: càng nhiều càng mượt mà càng lâu. `isInterrupted` được hỏi giữa các bước.
    func speak(_ text: String, steps: Int, isInterrupted: () -> Bool = { false }) throws -> [Float] {
        let ids = codes(of: text)
        let textIDs = try Tensor(ids, shape: [1, ids.count])
        let textMask = try Tensor([Float](repeating: 1, count: ids.count), shape: [1, 1, ids.count])

        let seconds = try duration.run(
            ["text_ids": textIDs, "style_dp": rhythm, "text_mask": textMask], output: "duration").floats().first ?? 0
        let samples = Int(Double(seconds) * Self.sampleRate)
        guard samples > 0, samples < Int(30 * Self.sampleRate) else { throw Problem.strangeLength }
        let meaning = try encoder.run(
            ["text_ids": textIDs, "style_ttl": timbre, "text_mask": textMask], output: "text_emb")

        let frames = (samples + Self.frame - 1) / Self.frame
        var noise = Noise()
        var latent = try Tensor(
            (0..<Self.channels * frames).map { _ in noise.next() }, shape: [1, Self.channels, frames])
        let latentMask = try Tensor([Float](repeating: 1, count: frames), shape: [1, 1, frames])
        let total = try Tensor([Float(steps)], shape: [1])
        for step in 0..<steps {
            if isInterrupted() { throw Problem.interrupted }
            latent = try estimator.run([
                "noisy_latent": latent, "text_emb": meaning, "style_ttl": timbre, "latent_mask": latentMask,
                "text_mask": textMask, "current_step": Tensor([Float(step)], shape: [1]), "total_step": total,
            ], output: "denoised_latent")
        }
        if isInterrupted() { throw Problem.interrupted }
        let wave = try vocoder.run(["latent": latent], output: "wav_tts").floats()
        return Self.cleaned(Array(wave.prefix(samples)))
    }

    /// Mô hình học chữ đã tách dấu, và câu phải có dấu câu ở cuối.
    private func codes(of text: String) -> [Int64] {
        let ending = text.last.map { ".!?,".contains($0) } ?? false ? "" : "."
        return "<vi>\(text)\(ending)</vi>".decomposedStringWithCompatibilityMapping.unicodeScalars.compactMap {
            let code = Int($0.value)
            return indexer.indices.contains(code) && indexer[code] >= 0 ? indexer[code] : nil
        }
    }

    // MARK: Đuôi câu

    /// Cuối câu đôi khi có tiếng rè sau khoảng lặng: cắt đi rồi nhỏ dần cho êm.
    /// Theo https://github.com/dogenthq/KorvaTTS, file audio_post.py.
    private static func cleaned(_ wave: [Float]) -> [Float] {
        let frame = Int(0.02 * sampleRate), pause = Int(0.05 * sampleRate)
        var quiet = 0, cut: Int?
        for start in stride(from: max(0, wave.count - Int(0.6 * sampleRate)), to: wave.count - frame, by: frame) {
            let power = wave[start..<start + frame].reduce(0) { $0 + $1 * $1 } / Float(frame)
            quiet = power < 0.0001 ? quiet + frame : 0
            if quiet >= pause { cut = start + frame - quiet }
        }
        var result = wave
        if let cut {
            let after = wave[min(cut + pause, wave.count)...]
            let peak = after.reduce(0) { max($0, abs($1)) }
            // Tiếng ngắn mà to bất thường là tiếng rè, còn lại là chữ thật.
            if peak < 0.05 || (peak >= 0.4 && after.count <= Int(0.35 * sampleRate)) {
                result = Array(wave.prefix(cut + pause))
            }
        }
        let fade = min(result.count, Int(0.03 * sampleRate))
        for index in 0..<fade { result[result.count - 1 - index] *= Float(index) / Float(fade) }
        return result
    }

    // MARK: Số liệu đầu vào

    private struct Style: Decodable {
        struct Part: Decodable {
            let data: [[[Float]]]
            let dims: [Int]

            var value: Tensor {
                get throws { try Tensor(data.flatMap { $0.flatMap(\.self) }, shape: dims) }
            }
        }

        let style_ttl, style_dp: Part
    }

    /// Nhiễu chuẩn lấy từ một gốc cố định, để cùng một câu thì lần nào nghe cũng giống nhau.
    private struct Noise {
        private var state: UInt64 = 7

        private mutating func uniform() -> Float {
            state &+= 0x9e37_79b9_7f4a_7c15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xbf58_476d_1ce4_e5b9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94d0_49bb_1331_11eb
            return Float((mixed ^ (mixed >> 31)) >> 40) / Float(1 << 24)
        }

        mutating func next() -> Float {
            sqrt(-2 * log(max(uniform(), 1e-7))) * cos(2 * .pi * uniform())
        }
    }
}
