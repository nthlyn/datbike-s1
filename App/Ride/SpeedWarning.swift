import AudioToolbox
import Foundation
import Observation

/// Nhắc quá tốc độ bằng rung và giọng nói. Chỉ chạy lúc đang ghi chuyến hoặc đang chỉ đường.
@MainActor
@Observable
final class SpeedWarning {
    var isOn: Bool {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "nhac-toc-do")
            prepareVoice()
        }
    }
    var limit: Int {
        didSet {
            UserDefaults.standard.set(limit, forKey: "muc-toc-do")
            prepareVoice()
        }
    }

    @ObservationIgnored private var alarm = SpeedAlarm()
    private let speaker: Speaker

    init(speaker: Speaker) {
        self.speaker = speaker
        isOn = UserDefaults.standard.object(forKey: "nhac-toc-do") as? Bool ?? true
        let saved = UserDefaults.standard.integer(forKey: "muc-toc-do")
        limit = SpeedAlarm.limits.contains(saved) ? saved : SpeedAlarm.usualLimit
    }

    func reset() {
        alarm = SpeedAlarm()
        prepareVoice()
    }

    /// Vừa vượt mức thì thường hơn vài km/h, tạo tiếng trước các câu đó.
    private func prepareVoice() {
        speaker.prepare(isOn ? (1...5).map { Self.words(speed: limit + $0) } : [], for: .speed)
    }

    private static func words(speed: Int) -> String { "Quá tốc độ, đang chạy \(speed)" }

    func check(speed: Double, at time: Date) {
        guard isOn, alarm.shouldWarn(speed: speed, limit: limit, at: time) else { return }
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        speaker.say(Self.words(speed: Int(speed.rounded())), as: .speed)
    }
}
