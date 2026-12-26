import SwiftUI

/// Tải, nghe thử và xóa giọng Quỳnh Như.
struct VoiceCard: View {
    let speaker: Speaker
    @State private var isAskingToRemove = false

    private var pack: VoicePack { speaker.pack }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Giọng Quỳnh Như")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(detail)
                        .font(.system(size: 14))
                        .foregroundStyle(isFailed ? Theme.danger : Theme.sub)
                        .monospacedDigit()
                }
                Spacer()
                switch pack.state {
                case .missing: link("Tải", action: pack.download)
                case .downloading: link("Thôi", action: pack.cancel)
                case .ready: link("Nghe thử") { speaker.say("300 mét nữa, rẽ phải vào Lê Lợi", as: .sample) }
                case .failed: link("Tải lại", action: speaker.downloadAgain)
                }
            }
            .padding(.vertical, 8)
            if case .downloading(let share) = pack.state {
                ProgressView(value: share)
                    .tint(Theme.accent)
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)
            }
            if pack.isReady {
                CardSeparator()
                HStack(spacing: 12) {
                    Text("Chiếm \(VoicePack.megabytes) MB trong máy")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    link("Xóa", color: Theme.danger) { isAskingToRemove = true }
                }
                .frame(minHeight: 46)
            }
        }
        .card()
        .animation(.smooth(duration: 0.2), value: pack.isReady)
        .confirmationDialog(
            "Xóa giọng Quỳnh Như? Muốn dùng lại thì phải tải lại \(VoicePack.megabytes) MB.",
            isPresented: $isAskingToRemove, titleVisibility: .visible
        ) {
            Button("Xóa giọng", role: .destructive, action: speaker.removeVoice)
            Button("Thôi", role: .cancel) {}
        }
    }

    private var isFailed: Bool {
        if case .failed = pack.state { true } else { false }
    }

    private var detail: String {
        switch pack.state {
        case .missing: "Tải một lần \(VoicePack.megabytes) MB, nên dùng Wi-Fi. Chưa tải thì app đọc bằng giọng có sẵn trong máy."
        case .downloading(let share): "Đang tải \(Int(share * 100))%"
        case .ready: "Đang dùng"
        case .failed(let reason): reason
        }
    }

    private func link(_ title: String, color: Color = Theme.accent, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(color)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
