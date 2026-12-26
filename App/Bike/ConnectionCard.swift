import SwiftUI

/// Mục Kết nối xe trong Cài đặt: đang nối xe nào, và các nút nối lại, tạm ngắt, ngắt, quên xe.
/// Chưa từng nối xe thật thì là của xe demo.
struct ConnectionCard: View {
    let model: AppModel
    @State private var isAskingToForget = false

    private var link: BikeLink { model.link }
    private var bike: Bike { model.bike }
    private var isReal: Bool { link.isOn || link.saved != nil }

    var body: some View {
        VStack(spacing: 0) {
            line(isReal ? "Quantum S1" : "Xe demo") {
                if isReal { LinkChip(link: link) } else { BikeStateChip(state: bike.state) }
            }
            CardSeparator()
            line("Firmware") { note(firmware) }
            ForEach(isReal ? link.actions : bike.actions, id: \.self) { action in
                CardSeparator()
                Button { perform(action) } label: {
                    line(action.title, color: action == .forget ? Theme.danger : Theme.accent) {
                        note(action.detail)
                    }
                }
                .buttonStyle(TapButtonStyle())
                .accessibilityLabel(action.title)
            }
        }
        .card()
        .animation(.smooth(duration: 0.2), value: link.phase)
        .animation(.smooth(duration: 0.2), value: bike.state)
        .confirmationDialog(
            "Quên xe này? Muốn dùng lại thì phải dò và nối từ đầu.", isPresented: $isAskingToForget,
            titleVisibility: .visible
        ) {
            Button("Quên xe", role: .destructive, action: forget)
            Button("Thôi", role: .cancel) {}
        }
    }

    private var firmware: String {
        guard isReal else { return DemoBike.firmware }
        return link.telemetry.info?.firmware ?? (link.phase == .live ? "Chưa đọc được" : "–")
    }

    private func perform(_ action: ConnectionAction) {
        switch action {
        case .pair: bike.pair()
        case .reconnect: if isReal { model.connectBike() } else { bike.state = .connected }
        case .pause: if isReal { link.pause() } else { bike.state = .paused }
        case .disconnect: if isReal { link.stop() } else { bike.state = .disconnected }
        case .forget: isAskingToForget = true
        }
    }

    private func forget() {
        guard isReal else {
            bike.state = .unpaired
            return
        }
        link.forget()
        // App không xóa được ghép đôi của iPhone.
        model.toast = Toast(text: "Đã quên xe. Trong Bluetooth của iPhone thì vẫn còn")
    }

    private func line(_ title: String, color: Color = Theme.ink, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
            Spacer(minLength: 0)
            trailing()
        }
        .lineLimit(1)
        .frame(minHeight: 46)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(Theme.sub)
    }
}

private enum ConnectionAction {
    case pair, reconnect, pause, disconnect, forget

    var title: String {
        switch self {
        case .pair: "Ghép với xe"
        case .reconnect: "Nối lại"
        case .pause: "Tạm ngắt"
        case .disconnect: "Ngắt kết nối"
        case .forget: "Quên xe"
        }
    }

    var detail: String {
        switch self {
        case .pair, .reconnect: ""
        case .pause: "mở lại app là tự nối"
        case .disconnect: "không tự nối nữa"
        case .forget: "xóa khỏi app"
        }
    }
}

private extension BikeLink {
    var actions: [ConnectionAction] {
        let forget: [ConnectionAction] = saved == nil ? [] : [.forget]
        return switch phase {
        case .off: [.reconnect] + forget
        case .working, .waiting, .live: (saved == nil ? [] : [.pause]) + [.disconnect] + forget
        case .paused, .choosing, .failed: [.reconnect, .disconnect] + forget
        }
    }
}

private extension Bike {
    var actions: [ConnectionAction] {
        switch state {
        case .connected, .away: [.pause, .disconnect, .forget]
        case .paused: [.reconnect, .disconnect, .forget]
        case .disconnected: [.reconnect, .forget]
        case .unpaired: [.pair]
        }
    }
}
