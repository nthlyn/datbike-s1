import Foundation
import Synchronization

/// Tạo tiếng cho các câu và cất trong máy, để tới lúc rẽ là có liền.
/// Câu sắp cần thì tạo trước lúc rảnh, câu cần ngay thì chen lên đầu.
actor VoiceStudio {
    private let modelFolder: URL
    private let soundFolder: URL
    private let queue = DispatchSerialQueue(label: "giong", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Bao nhiêu câu gấp đang chờ. Để ngoài hàng đợi vì lúc hỏi thì hàng đợi đang bận tạo câu khác.
    private nonisolated let urgent = Atomic<Int>(0)
    private nonisolated let isInBackground = Atomic<Bool>(false)
    /// Giọng tải về bị hỏng, hoặc máy không đủ sức. Mở lại app mới thử lại.
    private nonisolated let isBroken = Atomic<Bool>(false)

    private var model: VoiceModel?
    private var wanted: [String] = []
    private var isWorking = false
    private var restUntil = ContinuousClock.now
    private var unload: Task<Void, Never>?

    init(modelFolder: URL, soundFolder: URL) {
        self.modelFolder = modelFolder
        self.soundFolder = soundFolder
    }

    nonisolated var isUsable: Bool { !isBroken.load(ordering: .relaxed) }

    /// Tiếng đã tạo sẵn của câu này.
    nonisolated func ready(_ text: String) -> URL? {
        let file = file(for: text)
        return FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) ? file : nil
    }

    /// Tạo ngay câu này, bỏ dở câu đang tạo trước. nil là không tạo được.
    nonisolated func sound(for text: String) async -> URL? {
        if let file = ready(text) { return file }
        urgent.add(1, ordering: .relaxed)
        let file = await makeNow(text)
        urgent.subtract(1, ordering: .relaxed)
        return file
    }

    /// Các câu sắp cần, câu nào cần trước đứng trước. Danh sách mới thay danh sách cũ.
    nonisolated func prepare(_ texts: [String]) {
        Task { await replaceWanted(with: texts) }
    }

    nonisolated func setInBackground(_ value: Bool) {
        isInBackground.store(value, ordering: .relaxed)
    }

    /// Trả lại vài trăm MB bộ nhớ. Cần nữa thì nạp lại.
    func forget() {
        model = nil
    }

    /// Giọng vừa bị xóa, lần sau nạp lại từ file mới.
    func startOver() {
        forget()
        isBroken.store(false, ordering: .relaxed)
    }

    // MARK: Làm việc

    private func makeNow(_ text: String) -> URL? {
        // Đang gấp nên làm ít bước hơn một nửa, nghe vẫn rõ.
        try? make(text, steps: 8)
    }

    private func replaceWanted(with texts: [String]) async {
        wanted = texts
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        while isUsable, let text = wanted.first(where: { ready($0) == nil }) {
            if isInBackground.load(ordering: .relaxed), ContinuousClock.now < restUntil {
                try? await Task.sleep(until: restUntil)
                continue
            }
            _ = try? make(text, steps: 16) { self.urgent.load(ordering: .relaxed) > 0 }
            // Nhường cho câu gấp đang chờ.
            await Task.yield()
        }
    }

    private func make(_ text: String, steps: Int, isInterrupted: () -> Bool = { false }) throws -> URL {
        if let file = ready(text) { return file }
        let began = ContinuousClock.now, usedBefore = clock()
        defer {
            // Máy tắt app chạy nền nào dùng CPU nhiều quá, có máy đặt mức 60% trong 15 giây, nên chỉ dùng khoảng một phần ba:
            // https://developer.apple.com/forums/thread/758387
            let used = Double(clock() - usedBefore) / Double(CLOCKS_PER_SEC)
            restUntil = began + .seconds(used * 3)
            forgetLater()
        }
        do {
            let model = try model ?? VoiceModel(folder: modelFolder)
            self.model = model
            let wave = try model.speak(Spelling.spelled(text), steps: steps, isInterrupted: isInterrupted)
            let file = file(for: text)
            try FileManager.default.createDirectory(at: soundFolder, withIntermediateDirectories: true)
            try Self.wav(wave).write(to: file, options: .atomic)
            return file
        } catch VoiceModel.Problem.interrupted {
            throw VoiceModel.Problem.interrupted
        } catch {
            isBroken.store(true, ordering: .relaxed)
            model = nil
            throw error
        }
    }

    /// Nửa phút không ai cần thì trả bộ nhớ, và dọn bớt câu cũ.
    private func forgetLater() {
        unload?.cancel()
        unload = Task {
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            forget()
            removeOldSounds()
        }
    }

    // MARK: File tiếng

    /// Câu nào cũng ra một tên file cố định, để đi lại đường quen thì khỏi tạo lại.
    private nonisolated func file(for text: String) -> URL {
        let code = text.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        return soundFolder.appending(path: "nhu-\(String(code, radix: 16)).wav")
    }

    /// Mỗi câu chừng 300 KB, giữ 200 câu mới nhất.
    private func removeOldSounds() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: soundFolder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        guard files.count > 200 else { return }
        func date(_ file: URL) -> Date {
            (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        let newestFirst = files.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }
        for (file, _) in newestFirst.dropFirst(200) { try? FileManager.default.removeItem(at: file) }
    }

    private static func wav(_ wave: [Float]) -> Data {
        let samples = wave.map { Int16(max(-1, min(1, $0)) * 32767).littleEndian }
        let rate = UInt32(VoiceModel.sampleRate), size = UInt32(samples.count * 2)
        var data = Data()
        func add(_ value: some FixedWidthInteger) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); add(36 + size)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16))
        add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(size)
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
