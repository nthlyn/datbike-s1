import SwiftUI

/// Tab Xe: pin, bật tắt, khóa cổ, tìm xe. Có mấy lúc: đã nối, xe ở xa, đã ngắt, chưa ghép.
struct BikeDashboard: View {
    let model: AppModel

    private var bike: Bike { model.bike }
    /// Xe ở xa hoặc đã ngắt thì chỉ còn số cũ.
    private var isOut: Bool { bike.state != .connected }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Quantum S1")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if model.link.isOn { LinkChip(link: model.link) } else { BikeStateChip(state: bike.state) }
                }
                .frame(minHeight: 32)

                if model.link.isOn {
                    LiveBike(model: model)
                } else {
                    ConnectCard(action: model.connectBike)
                    demo
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 80)
        }
        .scrollBounceBehavior(.basedOnSize)
        .screenBackground(tint: 0x1d4a33, from: UnitPoint(x: 0.5, y: 0.2))
        .animation(.smooth(duration: 0.25), value: bike.state)
        .animation(.smooth(duration: 0.25), value: model.link.phase)
        .animation(.smooth(duration: 0.2), value: bike.isOn)
        .animation(.smooth(duration: 0.2), value: bike.isLocked)
    }

    @ViewBuilder
    private var demo: some View {
        if bike.state == .unpaired {
            EmptyCard(
                icon: "icon-xe-may", title: "Ghép với xe", detail: "Quẹt thẻ lên xe rồi bấm Ghép.",
                button: "Ghép", action: bike.pair)
        } else {
            BatteryDial(
                percent: bike.percent, caption: caption, isDimmed: isOut)
                .overlay { BlinkerArrow(side: bike.turnSignal, isLit: model.blinker.isLit) }
            controls
                .opacity(isOut ? 0.4 : 1)
                .padding(.top, 8)
                .padding(.bottom, 4)
            if bike.state == .away {
                Button(action: showParking) { Text("Xem chỗ đỗ xe").pillLook(.plain) }
                    .buttonStyle(TapButtonStyle())
            } else if isOut {
                Button { bike.state = .connected } label: { Text("Nối lại").pillLook(.plain) }
                    .buttonStyle(TapButtonStyle())
            }
            figures
        }

        DemoNote(text: "Xe demo: số là số mẫu, bấm không đụng tới xe thật. Bấm để xem từng lúc:") {
            ChoiceBar(choices: [.connected, .away, .unpaired], selection: state, label: \.label)
            if bike.state == .connected {
                ChoiceBar(
                    choices: [.left, nil, .right], selection: signal, label: signalLabel,
                    spokenLabel: spokenSignal)
            }
        }
        .padding(.top, 12)
    }

    private var state: Binding<BikeState> {
        Binding { bike.state } set: { bike.state = $0 }
    }

    // MARK: Xi nhan

    private var signal: Binding<TurnSide?> {
        Binding { bike.turnSignal } set: { bike.signal($0) }
    }

    private func signalLabel(_ side: TurnSide?) -> String {
        switch side {
        case .left: "Trái"
        case .right: "Phải"
        case nil: "Tắt xi nhan"
        }
    }

    private func spokenSignal(_ side: TurnSide?) -> String {
        side?.label ?? "Tắt xi nhan"
    }

    private var caption: String {
        isOut
            ? "pin lúc \(DemoBike.lastSeen)"
            : "còn khoảng \(Wording.kilometers(Battery.kilometers(percent: bike.percent)))"
    }

    // MARK: Nút điều khiển

    private var controls: some View {
        HStack(spacing: 22) {
            control(
                "icon-khoa", bike.isLocked ? "Đã khóa cổ" : "Khóa cổ",
                tint: bike.isLocked ? Theme.bikeOrange.opacity(0.4) : Theme.glass, action: bike.toggleLock)
            control(
                "icon-nguon", bike.isOn ? "Đang bật" : "Bật xe", size: 64,
                tint: bike.isOn ? Theme.accent : Color.white.opacity(0.14),
                ink: bike.isOn ? Theme.onAccent : Theme.ink, action: bike.togglePower)
            control("icon-coi", "Tìm xe", tint: Theme.glass, action: bike.honk)
        }
        .frame(maxWidth: .infinity)
    }

    private func control(
        _ icon: String, _ title: String, size: CGFloat = 48, tint: Color, ink: Color = Theme.ink,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(icon)
                    .resizable()
                    .frame(width: size * 0.44, height: size * 0.44)
                    .foregroundStyle(ink)
                    .frame(width: size, height: size)
                    .glassEffect(.regular.tint(tint).interactive(), in: .circle)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.ink)
            }
            .frame(minWidth: 84)
        }
        .buttonStyle(TapButtonStyle())
        .accessibilityLabel(title)
    }

    // MARK: Số của xe

    private var figures: some View {
        HStack(spacing: 7) {
            FigureTile(title: "Động cơ", value: isOut ? "–" : "\(bike.reading.motorTemperature)°C")
            FigureTile(title: "Pin", value: isOut ? "–" : "\(bike.reading.batteryTemperature)°C")
            FigureTile(title: "Tổng km", value: Wording.number(bike.reading.odometer))
        }
    }

    private func showParking() {
        if !model.goToParking() {
            model.toast = Toast(text: "Chưa lưu chỗ đỗ nào, ghi một chuyến là app nhớ")
        }
    }
}

/// Mũi tên chớp cạnh vòng pin, cùng nhịp với tiếng tích tắc.
struct BlinkerArrow: View {
    let side: TurnSide?
    let isLit: Bool

    var body: some View {
        if let side {
            Image(systemName: side == .left ? "arrowshape.left.fill" : "arrowshape.right.fill")
                .font(.system(size: 34))
                .foregroundStyle(Color(hex: 0x6ee787).opacity(isLit ? 1 : 0.15))
                .frame(maxWidth: .infinity, alignment: side == .left ? .leading : .trailing)
                .padding(.horizontal, 14)
                .accessibilityLabel("Đang \(side.label.lowercased())")
        }
    }
}

private extension TurnSide {
    var label: String { self == .left ? "Xi nhan trái" : "Xi nhan phải" }
}

/// Vòng cung phần trăm pin.
struct BatteryDial: View {
    let percent: Int
    let caption: String
    let isDimmed: Bool

    private let line = StrokeStyle(lineWidth: 6.7, lineCap: .round)

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                DialArc(share: 1).stroke(Color.white.opacity(0.09), style: line)
                DialArc(share: Double(percent) / 100).stroke(
                    LinearGradient(
                        colors: [Color(hex: 0x2f9f60), Color(hex: 0x8df0ae)], startPoint: .leading, endPoint: .trailing),
                    style: line)
            }
            .opacity(isDimmed ? 0.4 : 1)
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(percent)")
                        .font(.system(size: 54, weight: .bold))
                        .kerning(-2)
                    Text("%")
                        .font(.system(size: 22, weight: .bold))
                }
                .foregroundStyle(Theme.ink)
                Text(caption)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
            }
            .offset(y: 7)
        }
        .frame(width: 192, height: 150)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pin \(percent)%, \(caption)")
    }
}

/// Cung tròn hở ở dưới, kín được bao nhiêu thì tô bấy nhiêu.
private struct DialArc: Shape {
    let share: Double

    func path(in rect: CGRect) -> Path {
        let radius = rect.width / 2 - 3.35
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.minY + radius + 3.35), radius: radius,
            startAngle: .degrees(147), endAngle: .degrees(147 + 246 * share), clockwise: false)
        return path
    }
}

struct BikeStateChip: View {
    let state: BikeState

    var body: some View {
        StatusChip(text: state.label, color: color)
    }

    private var color: Color {
        switch state {
        case .connected: Color(hex: 0x6ee787)
        case .away: Theme.warning
        case .paused, .disconnected, .unpaired: Color(hex: 0x84988b)
        }
    }
}

/// Chấm màu và chữ ở góc trên.
struct StatusChip: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 28)
        .glassEffect(.regular.tint(Theme.glass), in: .capsule)
        .accessibilityElement(children: .combine)
    }
}
