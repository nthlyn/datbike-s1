import AudioToolbox
import AVFoundation
import Observation

/// Xe bật xi nhan thì điện thoại kêu tích tắc và rung theo, vì xi nhan của xe không kêu nên hay quên tắt.
/// Mới là bản xem thử: chạy theo xi nhan của xe demo và chỉ kêu lúc app đang mở.
@MainActor
@Observable
final class Blinker {
    var makesSound = UserDefaults.standard.object(forKey: "tieng-xi-nhan") as? Bool ?? true {
        didSet { UserDefaults.standard.set(makesSound, forKey: "tieng-xi-nhan") }
    }
    var vibrates = UserDefaults.standard.object(forKey: "rung-xi-nhan") as? Bool ?? true {
        didSet { UserDefaults.standard.set(vibrates, forKey: "rung-xi-nhan") }
    }
    /// Đèn đang ở nhịp sáng.
    private(set) var isLit = false

    private let tick = try? AVAudioPlayer(data: TickSound.tick)
    private let tock = try? AVAudioPlayer(data: TickSound.tock)
    @ObservationIgnored private var beats: Task<Void, Never>?

    func follow(_ side: TurnSide?) {
        beats?.cancel()
        isLit = false
        guard side != nil else { return }
        // Kêu cả khi máy để im lặng, và nhạc đang mở thì vẫn chạy.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        beats = Task { [weak self] in
            while !Task.isCancelled {
                self?.beat()
                try? await Task.sleep(for: .seconds(TickSound.halfBeat))
            }
        }
    }

    private func beat() {
        isLit.toggle()
        if makesSound { (isLit ? tick : tock)?.play() }
        if vibrates, isLit { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    }
}
