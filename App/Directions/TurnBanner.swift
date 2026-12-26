import SwiftUI

/// Băng báo rẽ lúc đang chạy: mũi tên, còn bao xa, rẽ vào đường nào, và nút loa để tắt mở giọng đọc.
struct TurnBanner: View {
    @Bindable var directions: Directions

    var body: some View {
        if directions.progress?.isOffRoute == true {
            banner(title: "Đi lệch đường", text: "Đang tìm đường lại") {
                ProgressView().controlSize(.large).tint(.white)
            }
        } else if let next = directions.nextTurn {
            banner(title: Wording.turnDistance(next.kilometers), text: directions.text(for: next.turn)) {
                TurnIcon(kind: next.turn.kind)
            }
        }
    }

    private func banner(title: String, text: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                icon().frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 24, weight: .semibold))
                        .monospacedDigit()
                    Text(text)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(text)")
            .accessibilityIdentifier("bao-re")
            Button { directions.isVoiceOn.toggle() } label: {
                Image(systemName: directions.isVoiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 17))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.15), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Đọc chỉ dẫn")
            .accessibilityAddTraits(directions.isVoiceOn ? .isSelected : [])
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glassEffect(.regular.tint(Color(hex: 0x1668c4).opacity(0.85)), in: .rect(cornerRadius: 26))
    }
}

/// Mũi tên của một chỗ rẽ. Phà và chỗ dừng thì dùng hình riêng.
struct TurnIcon: View {
    let kind: Turn.Kind

    var body: some View {
        if let lines = TurnArrow.lines(for: kind) {
            ZStack {
                TurnLines(lines: [lines.ring]).stroke(style: Self.pen(3.5)).opacity(0.4)
                TurnLines(lines: lines.arrow).stroke(style: Self.pen(lines.ring.isEmpty ? 5 : 3.5))
            }
        } else {
            Image(systemName: kind == .ferry ? "ferry.fill" : "mappin.circle.fill").resizable().scaledToFit()
        }
    }

    private static func pen(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

private struct TurnLines: Shape {
    let lines: [[TurnArrow.Dot]]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for line in lines { path.addLines(line.map { CGPoint(x: $0.x, y: $0.y) }) }
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}
