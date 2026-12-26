import AVFoundation
import UIKit
import os

/// Giọng nói duy nhất của app, dùng chung cho báo rẽ và nhắc quá tốc độ.
/// Tải giọng Quỳnh Như rồi thì đọc bằng giọng đó. Chưa tải, giọng lỗi hay tạo tiếng không kịp thì giọng có sẵn
/// trong máy đọc thay, để không lúc nào im.
/// Nghe được khi khóa màn hình, qua loa hoặc tai nghe. Nhạc đang mở thì nhỏ lại, podcast thì tạm dừng, nói xong trả lại:
/// https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/duckothers
@MainActor
final class Speaker: NSObject {
    let pack = VoicePack()

    private let studio: VoiceStudio
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var queue = SpeechQueue()
    /// Câu đang nói. Câu bị cắt ngang cũng báo về là đã xong, nên phải biết câu nào mới là câu hiện giờ.
    private var speaking: AnyObject?
    /// Câu đang chờ tạo tiếng.
    private var expected: UUID?
    private var isSessionOn = false
    private var turnOff: Task<Void, Never>?
    private var upcoming: [Topic: [String]] = [:]

    private lazy var voice = Self.bestVoice()

    enum Topic { case turn, speed }

    override init() {
        studio = VoiceStudio(modelFolder: pack.modelFolder, soundFolder: pack.soundFolder)
        super.init()
        synthesizer.delegate = self
        // Vừa tải thêm giọng trong Cài đặt của máy thì dùng luôn, khỏi mở lại app.
        observe(AVSpeechSynthesizer.availableVoicesDidChangeNotification) { $0.voice = Self.bestVoice() }
        observe(UIApplication.didEnterBackgroundNotification) { $0.studio.setInBackground(true) }
        observe(UIApplication.willEnterForegroundNotification) { $0.studio.setInBackground(false) }
        observe(UIApplication.didReceiveMemoryWarningNotification) { speaker in
            Task { await speaker.studio.forget() }
        }
    }

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (Speaker) -> Void) {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
    }

    /// Giọng tiếng Việt tốt nhất đang có trong máy.
    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "vi-VN" }
            .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "vi-VN")
    }

    func say(_ text: String, as kind: SpeechQueue.Line.Kind) {
        let line = SpeechQueue.Line(kind: kind, text: text, time: .now)
        if queue.add(line) { start(line) } else { note("chờ: \(text)") }
    }

    /// Các câu sắp cần, để tạo tiếng trước. Câu nào cần trước đứng trước.
    func prepare(_ texts: [String], for topic: Topic) {
        guard upcoming[topic] != texts else { return }
        upcoming[topic] = texts
        prepareUpcoming()
    }

    private func prepareUpcoming() {
        guard pack.isReady else { return }
        studio.prepare((upcoming[.turn] ?? []) + (upcoming[.speed] ?? []))
    }

    /// Người dùng tắt giọng báo rẽ hoặc kết thúc chỉ đường.
    func dropTurns() {
        prepare([], for: .turn)
        guard queue.dropTurns() else { return }
        silence()
        finished()
    }

    /// Bấm "Tải lại". Đủ file rồi mà không chạy được thì tải lại từ đầu, còn tải dở thì tải nốt.
    func downloadAgain() {
        if !studio.isUsable { removeVoice() }
        pack.download()
    }

    func removeVoice() {
        pack.remove()
        Task { await studio.startOver() }
    }

    // MARK: Nói

    private func start(_ line: SpeechQueue.Line) {
        turnOff?.cancel()
        silence()
        guard pack.isReady, studio.isUsable else { return speakWithSystem(line) }
        if let file = studio.ready(line.text) { return play(file, line) }
        let id = UUID(), asked = ContinuousClock.now
        expected = id
        Task {
            let file = await studio.sound(for: line.text)
            note("tạo mất \(ContinuousClock.now - asked): \(line.text)")
            if !studio.isUsable { pack.reportBroken() }
            answer(id, file, line)
        }
        Task {
            try? await Task.sleep(for: .seconds(patience(for: line.kind)))
            answer(id, nil, line)
        }
    }

    /// Chờ tạo tiếng được bao nhiêu giây. Câu báo rẽ đọc trước chỗ rẽ 7 giây nên trễ hơn một giây vẫn kịp.
    private func patience(for kind: SpeechQueue.Line.Kind) -> Double {
        switch kind {
        case .turnNow: 1.2
        case .turn, .speed: 4
        case .sample: 14
        }
    }

    /// Tạo xong hoặc hết giờ chờ, cái nào tới trước thì theo cái đó.
    private func answer(_ id: UUID, _ file: URL?, _ line: SpeechQueue.Line) {
        guard expected == id else { return }
        expected = nil
        if let file { play(file, line) } else { speakWithSystem(line) }
    }

    private func play(_ file: URL, _ line: SpeechQueue.Line) {
        let wasOn = isSessionOn
        guard openSession() else { return skip(line) }
        guard let player = try? AVAudioPlayer(contentsOf: file) else {
            try? FileManager.default.removeItem(at: file)
            return speakWithSystem(line)
        }
        player.delegate = self
        self.player = player
        speaking = player
        guard player.play(atTime: player.deviceCurrentTime + delay(wasOn)) else { return speakWithSystem(line) }
        note("nói (Quỳnh Như): \(line.text)")
    }

    private func speakWithSystem(_ line: SpeechQueue.Line) {
        let words = AVSpeechUtterance(string: line.text)
        words.voice = voice
        words.preUtteranceDelay = delay(isSessionOn)
        guard openSession() else { return skip(line) }
        speaking = words
        synthesizer.speak(words)
        note("nói (\(voice?.identifier ?? "không có giọng Việt")): \(line.text)")
    }

    /// Tai nghe Bluetooth cần một chút để mở tiếng, không chờ thì mất chữ đầu.
    private func delay(_ wasOn: Bool) -> Double { wasOn ? 0 : 0.3 }

    private func skip(_ line: SpeechQueue.Line) {
        note("không mở được tiếng, bỏ: \(line.text)")
        finished()
    }

    /// Ngừng câu đang nói hoặc đang chờ tạo tiếng.
    private func silence() {
        speaking = nil
        expected = nil
        player?.stop()
        player = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    /// Đang có cuộc gọi thì máy không cho mở, lúc đó thôi không nói.
    private func openSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try session.setActive(true)
            isSessionOn = true
        } catch {
            isSessionOn = false
        }
        return isSessionOn
    }

    private func finished() {
        speaking = nil
        player = nil
        if let line = queue.next(at: .now) { return start(line) }
        // Trả tiếng ngay lúc vừa nói xong thì máy báo lỗi: https://developer.apple.com/forums/thread/759553
        turnOff = Task {
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            isSessionOn = false
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                note("trả tiếng lại cho app khác")
            } catch {
                note("trả tiếng bị lỗi: \(error.localizedDescription)")
            }
        }
    }

    private func ended(_ id: ObjectIdentifier) {
        guard let speaking, ObjectIdentifier(speaking) == id else { return }
        note("xong")
        finished()
    }

    /// Chỉ bản bấm thử mới ghi lại đã nói gì, bản cài thật thì không.
    private func note(_ text: String) {
        #if DEBUG
        Logger(subsystem: "datbike", category: "giong").notice("GIONG \(text, privacy: .public)")
        #endif
    }
}

extension Speaker: AVSpeechSynthesizerDelegate {
    // Bị cắt ngang thì có bản iOS gọi didCancel, có bản gọi didFinish: https://developer.apple.com/forums/thread/691347
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in ended(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in ended(id) }
    }
}

extension Speaker: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in ended(id) }
    }
}
