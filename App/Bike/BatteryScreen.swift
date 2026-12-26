import SwiftUI

/// Tab Pin: đang sạc, sức khỏe pin, lịch sử pin và quãng đường, nhắc sạc cân bằng cell.
struct BatteryScreen: View {
    let model: AppModel
    @State private var period = HistoryPeriod.week

    private var bike: Bike { model.bike }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Pin")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if model.link.isOn { LinkChip(link: model.link) } else if bike.state == .connected { chargingSwitch }
                }
                .frame(minHeight: 32)

                if model.link.isOn {
                    LiveBattery(model: model)
                } else if bike.state == .unpaired {
                    EmptyCard(
                        icon: "icon-pin", title: "Chưa có số liệu pin", detail: "Ghép với xe để xem.",
                        button: "Ghép với xe") { model.tab = .bike }
                } else {
                    if bike.isCharging {
                        ChargingCard(bike: bike).transition(.opacity)
                    }
                    HealthCard(
                        isGood: bike.health.isGood, capacity: "\(bike.health.capacity)%", cycles: bike.health.cycles,
                        cells: bike.reading.cells)
                    history(DemoBike.history(period))
                    Text("Các số ở trên là của xe demo")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.sub)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                BalanceCard(reminder: model.balance)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 80)
        }
        .scrollBounceBehavior(.basedOnSize)
        .screenBackground(tint: 0x16382a, from: UnitPoint(x: 0.9, y: 0))
        .animation(.smooth(duration: 0.25), value: bike.state)
        .animation(.smooth(duration: 0.25), value: bike.isCharging)
    }

    /// Xe demo không biết cắm sạc, nên bấm ở đây để xem lúc đang sạc.
    private var chargingSwitch: some View {
        Button { bike.isCharging.toggle() } label: {
            Text(bike.isCharging ? "Xem lúc thường" : "Xem lúc đang sạc")
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 13)
                .frame(minHeight: 32)
                .glassEffect(.regular.tint(Theme.glass).interactive(), in: .capsule)
                .padding(.vertical, 6)
        }
        .buttonStyle(TapButtonStyle())
        .padding(.vertical, -6)
    }

    @ViewBuilder
    private func history(_ history: BatteryHistory) -> some View {
        ChoiceBar(choices: HistoryPeriod.allCases, selection: $period, label: \.label, isGlass: true)
        HStack(spacing: 7) {
            FigureTile(title: "Đã đi", value: "\(Wording.number(history.kilometers)) km")
            FigureTile(title: "Lần sạc", value: "\(history.charges)")
            FigureTile(title: "Hay sạc ở", value: history.usualPlace)
        }
        // Đổi khoảng thời gian thì vẽ lại từ đầu, để cột đang chọn về ngày mới nhất.
        BarCard(
            title: "Pin cuối ngày", period: period, days: history.days, value: \.percent, unit: "%", ceiling: 100,
            color: Color(hex: 0x33b069), pickedColor: Color(hex: 0x46ee8e))
            .id(period)
        BarCard(
            title: "Quãng đường", period: period, days: history.days, value: \.kilometers, unit: " km",
            color: Color(hex: 0x3a8bdc), pickedColor: Color(hex: 0x4ebcff))
            .id(period)
    }
}

/// Đang sạc: chọn sạc tới mức nào thì báo, mất bao lâu, và nút sạc nhanh phải bấm tay.
private struct ChargingCard: View {
    @Bindable var bike: Bike

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Đang sạc")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(Wording.number(bike.isFastCharging ? Charging.fastWatts : Charging.usualWatts)) W")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
            }
            .padding(.top, 6)
            bar.padding(.vertical, 10)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(bike.percent)%")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("tới \(bike.chargeTarget)% mất \(Wording.chargingTime(bike.hoursToTarget))")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.sub)
            }
            Text("Lúc đó chạy được khoảng \(Wording.kilometers(Battery.kilometers(percent: bike.chargeTarget)))")
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
                .padding(.top, 2)
                .padding(.bottom, 8)
            CardSeparator()
            SettingToggle(title: "Báo khi tới \(bike.chargeTarget)%", isOn: $bike.alertsAtTarget)
            ChoiceBar(
                choices: Charging.targets, selection: $bike.chargeTarget, label: { "\($0)" },
                spokenLabel: { "Sạc tới \($0)%" })
                .padding(.bottom, 10)
            Button { bike.isFastCharging.toggle() } label: {
                Text(bike.isFastCharging ? "Về sạc thường" : "Sạc nhanh")
                    .pillLook(bike.isFastCharging ? .plain : .main)
            }
            .buttonStyle(TapButtonStyle())
            if !bike.isFastCharging {
                Text("Chỉ bật khi ổ điện chắc chắn.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
        }
        .card()
        .animation(.smooth(duration: 0.2), value: bike.isFastCharging)
        .animation(.smooth(duration: 0.2), value: bike.chargeTarget)
    }

    /// Phần đậm là pin đang có, phần nhạt là chỗ sẽ sạc thêm.
    private var bar: some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.background)
                Capsule()
                    .fill(Theme.accent.opacity(0.3))
                    .frame(width: area.size.width * Double(bike.chargeTarget) / 100)
                Capsule()
                    .fill(LinearGradient(
                        colors: [Color(hex: 0x33b069), Color(hex: 0x8df0ae)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: area.size.width * Double(bike.percent) / 100)
            }
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }
}

/// Biểu đồ cột. Chạm cột nào thì số của cột đó hiện ở góc phải, lúc đầu là cột mới nhất.
private struct BarCard: View {
    let title: String
    let period: HistoryPeriod
    let days: [BatteryDay]
    let value: KeyPath<BatteryDay, Int>
    let unit: String
    /// Đỉnh biểu đồ. Không có thì lấy cột cao nhất.
    var ceiling: Int?
    let color: Color
    let pickedColor: Color

    @State private var tapped: Int?
    @State private var width: CGFloat = 1

    private static let height: CGFloat = 74

    private var picked: Int { tapped ?? days.count - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if days.indices.contains(picked) {
                    Text(caption(days[picked]))
                        .font(.system(size: 14))
                        .monospacedDigit()
                        .foregroundStyle(Theme.sub)
                }
            }
            VStack(spacing: 6) {
                bars
                axis
            }
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .onTapGesture { point in
                tapped = min(max(Int(point.x / width * CGFloat(days.count)), 0), days.count - 1)
            }
        }
        .padding(.vertical, 6)
        .card()
    }

    private var bars: some View {
        let top = max(ceiling ?? days.map { $0[keyPath: value] }.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(days.indices, id: \.self) { index in
                UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                    .fill(index == picked ? pickedColor : color)
                    .frame(maxWidth: 18)
                    .frame(height: max(2, Self.height * CGFloat(days[index][keyPath: value]) / CGFloat(top)))
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(caption(days[index]))
            }
        }
        .frame(height: Self.height, alignment: .bottom)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private var axis: some View {
        // 30 ngày thì chỉ ghi ngày đầu, giữa và cuối cho đỡ chật.
        let shown = period == .month ? [0, (days.count - 1) / 2, days.count - 1] : Array(days.indices)
        return HStack(spacing: 2) {
            ForEach(shown, id: \.self) { index in
                if period == .month, index > 0 { Spacer(minLength: 0) }
                Text(Wording.column(days[index].date, in: period))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
                    .lineLimit(1)
                    .frame(maxWidth: period == .month ? nil : .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func caption(_ day: BatteryDay) -> String {
        "\(Wording.column(day.date, in: period)): \(Wording.number(day[keyPath: value]))\(unit)"
    }
}

/// Sức khỏe pin: dung lượng còn lại, số chu kỳ, và điện áp từng cell. Cell cao nhất màu sáng, thấp nhất màu cam.
/// Số của từng cell thì bấm mới xổ ra.
struct HealthCard: View {
    /// Chưa đủ số để chấm thì để trống.
    let isGood: Bool?
    let capacity: String
    let cycles: Int?
    /// mV. Chưa đọc được thì rỗng.
    let cells: [Int]
    @State private var showsCells = false

    private var highest: Int { cells.max() ?? 0 }
    private var lowest: Int { cells.min() ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Sức khỏe pin")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let isGood {
                    Label(
                        isGood ? "Tốt" : "Đã chai", systemImage: isGood ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isGood ? Color(hex: 0x6ee787) : Theme.warning)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                figure(capacity, "dung lượng")
                figure(cycles.map { "\($0) lần" } ?? "–", "chu kỳ sạc")
                figure(cells.isEmpty ? "–" : "\(highest - lowest) mV", "lệch cell")
            }
            if !cells.isEmpty {
                CardSeparator()
                bars
                VStack(spacing: 0) {
                    cellsButton
                    if showsCells { list.transition(.opacity) }
                }
                .padding(.bottom, -6)
            }
        }
        .padding(.vertical, 6)
        .card()
        .animation(.smooth(duration: 0.25), value: showsCells)
    }

    // MARK: Từng cell

    private var cellsButton: some View {
        Button { showsCells.toggle() } label: {
            HStack(spacing: 8) {
                Text(showsCells ? "Ẩn \(cells.count) cell" : "Xem \(cells.count) cell")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.sub)
                    .rotationEffect(.degrees(showsCells ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(TapButtonStyle())
    }

    /// Đọc từ trên xuống, hết cột trái rồi qua cột phải.
    private var list: some View {
        let half = (cells.count + 1) / 2
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 22) {
                column(0..<half)
                column(half..<cells.count)
            }
            Text("mV là phần cao hơn cell thấp nhất")
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
        }
        .padding(.bottom, 10)
    }

    private func column(_ range: Range<Int>) -> some View {
        VStack(spacing: 0) {
            ForEach(range, id: \.self) { index in
                HStack(spacing: 0) {
                    Text("\(index + 1)")
                        .foregroundStyle(Theme.sub)
                        .frame(width: 26, alignment: .leading)
                    Text(Wording.volts(cells[index]))
                        .fontWeight(.medium)
                        .foregroundStyle(isOdd(cells[index]) ? color(cells[index]) : Theme.ink)
                    Spacer(minLength: 4)
                    Text(cells[index] == lowest ? "0" : "+\(cells[index] - lowest)")
                        .foregroundStyle(Theme.sub)
                }
                .font(.system(size: 15).monospacedDigit())
                .lineLimit(1)
                .frame(minHeight: 28)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Cell \(index + 1), \(Wording.volts(cells[index])), +\(cells[index] - lowest) mV")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.ink)
            Text(label).font(.system(size: 14)).foregroundStyle(Theme.sub)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(cells.indices, id: \.self) { index in
                Capsule()
                    .fill(color(cells[index]))
                    .frame(maxWidth: .infinity)
                    // Chừa 10 mV ở dưới để cell thấp nhất vẫn còn thấy cột.
                    .frame(height: 32 * CGFloat(cells[index] - lowest + 10) / CGFloat(highest - lowest + 10))
            }
        }
        .frame(height: 32, alignment: .bottom)
        .accessibilityHidden(true)
    }

    /// Cao nhất hoặc thấp nhất. Mọi cell bằng nhau thì không có cell nào khác thường.
    private func isOdd(_ cell: Int) -> Bool {
        highest != lowest && (cell == lowest || cell == highest)
    }

    private func color(_ cell: Int) -> Color {
        guard isOdd(cell) else { return Color(hex: 0x2f6d4a) }
        return cell == lowest ? Theme.bikeOrange : Theme.accent
    }
}

/// Nhắc sạc đầy theo kỳ. Tắt thì giấu phần còn lại.
private struct BalanceCard: View {
    let reminder: BalanceReminder

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingToggle(title: "Nhắc sạc cân bằng cell", isOn: isOn)
            if reminder.isOn {
                CardSeparator()
                HStack(spacing: 12) {
                    status
                    Spacer(minLength: 0)
                    Button(action: reminder.charged) {
                        Text("Vừa sạc xong")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(TapButtonStyle())
                }
                .padding(.vertical, 5)
                ChoiceBar(
                    choices: BalancePlan.choices, selection: weeks, label: { "\($0) tuần" },
                    spokenLabel: { "Mỗi \($0) tuần" })
                    .padding(.bottom, 8)
            }
        }
        .card()
        .animation(.smooth(duration: 0.2), value: reminder.isOn)
    }

    /// Qua ngày thì chữ phải tự đổi, kể cả khi app vẫn đang mở.
    private var status: some View {
        TimelineView(.everyMinute) { now in
            let isDue = reminder.plan.isDue(at: now.date)
            VStack(alignment: .leading, spacing: 1) {
                Text(isDue ? "Tới kỳ rồi" : Wording.day(reminder.plan.due()))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isDue ? Theme.warning : Theme.ink)
                Text("Sạc 100%, cắm thêm 1 giờ")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var isOn: Binding<Bool> {
        Binding { reminder.isOn } set: { on in Task { await reminder.turn(on: on) } }
    }

    private var weeks: Binding<Int> {
        Binding { reminder.plan.weeks } set: { reminder.setWeeks($0) }
    }
}
