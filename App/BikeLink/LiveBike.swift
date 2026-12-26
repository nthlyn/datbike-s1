import SwiftUI
import UIKit

/// Tab Xe khi nối xe thật: số đọc được, và từng bước đọc tới đâu. Mục nào chưa đọc được thì để gạch, không điền số demo.
struct LiveBike: View {
    let model: AppModel

    private var link: BikeLink { model.link }
    private var data: BikeTelemetry { link.telemetry }
    private var isLive: Bool { link.phase == .live }

    var body: some View {
        if let percent = data.percent {
            BatteryDial(percent: percent, caption: caption, isDimmed: !isLive)
                .overlay { BlinkerArrow(side: data.dashboard?.turn, isLit: model.blinker.isLit) }
                .padding(.bottom, 8)
        }
        if !data.isEmpty { figures }
        if link.canHonk {
            Button(action: model.honk) { Text("Tìm xe").pillLook(.plain) }
                .buttonStyle(TapButtonStyle())
        }
        StepsCard(link: link)
        if !link.choices.isEmpty { choices }
        buttons
    }

    private var caption: String {
        if !isLive, let time = link.lastHeard { return "pin lúc \(Wording.clock(time))" }
        return data.dashboard?.kilometersLeft.map { "xe báo còn \(Wording.kilometers($0))" } ?? "đọc từ xe"
    }

    private var figures: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                FigureTile(title: "Động cơ", value: Self.degrees(data.motorTemperature))
                FigureTile(title: "Pin", value: Self.degrees(data.batteryTemperature))
                FigureTile(title: "Tổng km", value: data.odometer.map { Wording.number(Int($0)) } ?? "–")
            }
            HStack(spacing: 7) {
                FigureTile(title: "Điện áp", value: data.voltage.map { "\(Wording.decimal($0)) V" } ?? "–")
                FigureTile(title: "Dòng điện", value: data.current.map { "\(Wording.decimal($0)) A" } ?? "–")
                FigureTile(title: "Tốc độ", value: data.dashboard.map { Wording.speed($0.speed) } ?? "–")
            }
        }
        .opacity(isLive ? 1 : 0.5)
    }

    static func degrees(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))°C" } ?? "–"
    }

    // MARK: Tự chọn xe

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(link.phase == .choosing ? "Chọn xe" : "Nhận ra xe trong này thì bấm vào")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.vertical, 8)
            ForEach(link.choices) { bike in
                CardSeparator()
                Button { link.start(with: bike) } label: {
                    Text(bike.label)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(TapButtonStyle())
            }
        }
        .card()
    }

    // MARK: Nút

    private var buttons: some View {
        VStack(spacing: 3) {
            Button(action: copyReport) { Text("Chép kết quả").pillLook(.main) }
            HStack(spacing: 8) {
                if link.saved != nil, !isLive, link.phase != .paused {
                    Button(action: link.searchAgain) { Text("Dò lại xe").pillLook(.plain) }
                } else {
                    Button { link.start() } label: { Text("Nối lại").pillLook(.plain) }
                }
                Button(action: link.stop) { Text("Về xe demo").pillLook(.plain) }
            }
        }
        .buttonStyle(TapButtonStyle())
    }

    private func copyReport() {
        let device = UIDevice.current
        UIPasteboard.general.string = link.report(
            app: "\(AppVersion.version) build \(AppVersion.build)", phone: "\(device.systemName) \(device.systemVersion)")
        model.toast = Toast(text: "Đã chép, dán vào chat cho Claude")
    }
}

/// Từng bước nối và đọc: được thì ghi đọc ra gì, hỏng thì ghi lý do.
private struct StepsCard: View {
    let link: BikeLink

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Đọc từ xe")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
            ForEach(LinkStep.allCases, id: \.self) { step in
                row(step, link.marks[step])
            }
            if case .failed = link.marks[.find] { hint("Bật xe, đứng sát xe, tắt hẳn app khác đang nối xe rồi thử lại.") }
            if link.phase == .waiting { hint("Xe chưa ở gần. Để app mở, xe bật gần đây là tự nối.") }
            if link.phase == .paused { hint("Đang tạm ngắt, máy khác nối được xe. Mở lại app là tự nối.") }
            CardSeparator()
            hint("Đọc theo cách của DuBike, chưa ai thử trên xe 1.15. So số với đồng hồ xe, rồi bấm Chép kết quả gửi Claude.")
        }
        .padding(.vertical, 8)
        .card()
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(Theme.sub)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ step: LinkStep, _ mark: BikeLink.Mark?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            icon(mark).frame(width: 18)
            Text(step.label)
                .foregroundStyle(mark == nil ? Theme.sub : Theme.ink)
                .frame(width: 104, alignment: .leading)
            Text(detail(mark))
                .foregroundStyle(isBroken(mark) ? Theme.warning : Theme.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 14))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func icon(_ mark: BikeLink.Mark?) -> some View {
        switch mark {
        case .done: Image(systemName: "checkmark").foregroundStyle(Theme.accent)
        case .failed: Image(systemName: "xmark").foregroundStyle(Theme.warning)
        case .running: Image(systemName: "ellipsis").foregroundStyle(Theme.ink)
        case nil: Image(systemName: "minus").foregroundStyle(Theme.sub.opacity(0.5))
        }
    }

    private func detail(_ mark: BikeLink.Mark?) -> String {
        switch mark {
        case .done(let text), .failed(let text): text
        case .running: "Đang chờ"
        case nil: ""
        }
    }

    private func isBroken(_ mark: BikeLink.Mark?) -> Bool {
        if case .failed = mark { true } else { false }
    }
}

/// Mời nối xe thật, nằm trên đầu tab Xe lúc đang hiện xe demo.
struct ConnectCard: View {
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Đang xem xe demo")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("Bật xe, đứng gần rồi bấm nối")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
            }
            Spacer(minLength: 0)
            Button(action: action) { Text("Nối xe thật").pillLook(.main) }
                .buttonStyle(TapButtonStyle())
                .frame(width: 116)
        }
        .padding(.vertical, 3)
        .card()
    }
}

/// Tab Pin khi nối xe thật.
struct LiveBattery: View {
    let model: AppModel

    private var data: BikeTelemetry { model.link.telemetry }

    var body: some View {
        if data.percent == nil, data.battery == nil {
            EmptyCard(
                icon: "icon-pin", title: "Chưa đọc được pin", detail: "Tab Xe ghi rõ đang kẹt ở bước nào.",
                button: "Mở tab Xe") { model.tab = .bike }
        } else {
            if model.link.phase != .live, let time = model.link.lastHeard {
                Text("Số đọc lúc \(Wording.clock(time))")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
                    .padding(.horizontal, 6)
            }
            HStack(spacing: 7) {
                FigureTile(title: "Pin", value: data.percent.map { "\($0)%" } ?? "–")
                FigureTile(title: "Điện áp", value: data.voltage.map { "\(Wording.decimal($0)) V" } ?? "–")
                FigureTile(title: "Dòng điện", value: data.current.map { "\(Wording.decimal($0)) A" } ?? "–")
            }
            HStack(spacing: 7) {
                FigureTile(title: "Nhiệt pin", value: LiveBike.degrees(data.batteryTemperature))
                FigureTile(title: "Cắm sạc", value: data.battery?.isCharging.map { $0 ? "Đang sạc" : "Không" } ?? "–")
                FigureTile(title: "Lỗi pin", value: data.battery?.fault.map { $0 == 0 ? "Không" : "Mã \($0)" } ?? "–")
            }
            if let battery = data.battery {
                HealthCard(
                    isGood: nil, capacity: battery.ampHours.map { "\(Wording.decimal($0)) Ah" } ?? "–",
                    cycles: battery.cycles, cells: battery.cells)
            }
        }
    }
}

extension BikeLink {
    /// Đang nối tới đâu, viết ngắn.
    var label: String {
        switch phase {
        case .off: "Đã ngắt"
        case .working: "Đang nối"
        case .choosing: "Chọn xe"
        case .live: telemetry.isEmpty ? "Đã nối, chưa có số" : "Đã nối"
        case .waiting: "Đang chờ xe"
        case .paused: "Tạm ngắt"
        case .failed: "Chưa nối được"
        }
    }
}

/// Xe thật đang ở đâu, hiện ở góc trên tab Xe và trong Cài đặt.
struct LinkChip: View {
    let link: BikeLink

    var body: some View {
        StatusChip(text: link.label, color: color)
    }

    private var color: Color {
        switch link.phase {
        case .live where !link.telemetry.isEmpty: Color(hex: 0x6ee787)
        case .off, .paused: Color(hex: 0x84988b)
        case .failed: Theme.danger
        default: Theme.warning
        }
    }
}
