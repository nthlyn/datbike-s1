import SwiftUI
import UIKit

/// Màu lấy từ docs/mau_giao_dien.html.
enum Theme {
    static let background = Color(hex: 0x0b1410)
    static let card = Color(hex: 0x121f18)
    static let line = Color(hex: 0x2d4636)
    static let ink = Color(hex: 0xdcefe0)
    static let sub = Color(hex: 0xb4d2bc)
    static let accent = Color(hex: 0x5fd98a)
    static let onAccent = Color(hex: 0x06150c)
    static let danger = Color(hex: 0xff8a8d)
    static let warning = Color(hex: 0xffab66)
    static let mapBlue = Color(hex: 0x58b4ff)
    static let bikeOrange = Color(hex: 0xff9f55)
    static let tripYellow = Color(hex: 0xffd35c)
    static let recording = Color(hex: 0xe5484d)
    static let settingsPurple = Color(hex: 0xb9a2ff)
    static let glass = Color(hex: 0x0e1b15).opacity(0.72)
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat(hex >> 16 & 0xff) / 255,
            green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: alpha)
    }
}

extension StationKind {
    var iconName: String {
        switch self {
        case .hotel: "icon-khach-san"
        case .drink: "icon-quan-nuoc"
        case .food: "icon-quan-an"
        case .other: "icon-khac"
        }
    }

    /// Hai đầu của dải màu, và màu đậm dùng khi ghim đang chọn.
    var colors: (light: UInt32, main: UInt32, dark: UInt32) {
        switch self {
        case .hotel: (0xdcc4ff, 0xa77bf3, 0x5b2bb5)
        case .drink: (0xa5ecff, 0x35b3e3, 0x0a6f99)
        case .food: (0xffcf9a, 0xff8d3f, 0xb84a00)
        case .other: (0x8df0ae, 0x38b96a, 0x137a3c)
        }
    }
}

extension View {
    func card(radius: CGFloat = 26) -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).stroke(Theme.line) }
    }

    /// Nền của các tab không phải bản đồ: tối, ánh màu nhẹ ở góc trên.
    func screenBackground(tint: UInt32, from corner: UnitPoint) -> some View {
        background {
            ZStack {
                Theme.background
                RadialGradient(
                    colors: [Color(hex: tint), .clear], center: corner, startRadius: 0, endRadius: 420)
            }
            .ignoresSafeArea()
        }
    }
}

struct CardSeparator: View {
    var body: some View {
        Rectangle().fill(Color(hex: 0x22362a)).frame(height: 1)
    }
}

struct KindBadge: View {
    let kind: StationKind

    var body: some View {
        Image(kind.iconName)
            .resizable()
            .frame(width: 15, height: 15)
            .foregroundStyle(Color(hex: 0x0b0f14))
            .frame(width: 25, height: 25)
            .background(
                LinearGradient(
                    colors: [Color(hex: kind.colors.light), Color(hex: kind.colors.main)],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .circle)
            .accessibilityLabel(kind.label)
    }
}

/// Nút viên thuốc: nhìn cao 38, vùng chạm 44.
struct PillButtonStyle: ButtonStyle {
    enum Look { case main, plain, danger }
    var look = Look.plain
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pillLook(look)
            .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.5)
    }
}

extension View {
    func pillLook(_ look: PillButtonStyle.Look) -> some View {
        font(.system(size: 15, weight: .semibold))
            .foregroundStyle(look == .main ? Theme.onAccent : look == .danger ? Theme.danger : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(look == .main ? Theme.accent : Color.white.opacity(0.12), in: .capsule)
            .padding(.vertical, 3)
            .contentShape(.rect)
    }
}

/// Dùng cho nút nằm trong tab vuốt được mà bấm nhầm là có chuyện, như bật xe hay sạc nhanh.
/// Nút thường vẫn chạy khi đặt ngón tay lên nó rồi vuốt qua tab khác, vì cả trang trôi theo ngón tay.
struct TapButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .onTapGesture { configuration.trigger() }
    }
}

/// Nút tròn bằng kính, chỉ có icon.
struct RoundButton: View {
    let icon: String
    let label: String
    var color = Theme.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .glassEffect(.regular.tint(Theme.glass).interactive(), in: .circle)
                .padding(3)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Thanh chọn một trong vài mức.
struct ChoiceBar<Choice: Hashable>: View {
    let choices: [Choice]
    @Binding var selection: Choice
    let label: (Choice) -> String
    /// Dành cho VoiceOver, khi chữ trên thanh ngắn quá.
    var spokenLabel: ((Choice) -> String)?
    var isGlass = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.self) { choice in
                let isChosen = selection == choice
                Button { selection = choice } label: {
                    Text(label(choice))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isChosen ? Theme.ink : Theme.sub)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Color.white.opacity(isChosen ? 0.2 : 0), in: .capsule)
                        .padding(.vertical, 3)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spokenLabel?(choice) ?? label(choice))
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .background {
            if isGlass {
                Color.clear.glassEffect(.regular.tint(Theme.glass), in: .capsule)
            } else {
                Capsule().fill(Theme.background)
            }
        }
    }
}

/// Công tắc trong Cài đặt.
struct SettingToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(title, isOn: $isOn)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .tint(Color(hex: 0x33b069))
            .frame(minHeight: 46)
    }
}

/// Ô nhỏ chia ba: tên ở trên, số ở dưới.
struct FigureTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).stroke(Theme.line) }
        .accessibilityElement(children: .combine)
    }
}

/// Thẻ hiện khi chưa ghép xe, có đúng một việc để làm.
struct EmptyCard: View {
    let icon: String
    let title: String
    let detail: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Image(icon)
                .resizable()
                .frame(width: 38, height: 38)
                .foregroundStyle(Theme.sub)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 8)
            Text(detail)
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
                .padding(.top, 2)
            Button(action: action) { Text(button).pillLook(.main) }
                .buttonStyle(TapButtonStyle())
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .card()
    }
}

/// Khung viền đứt: phần quanh đây là của xe demo, chưa phải xe thật.
struct DemoNote<Content: View>: View {
    let text: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
                .fixedSize(horizontal: false, vertical: true)
            content
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(Color(hex: 0x3d5a49), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
    }
}
