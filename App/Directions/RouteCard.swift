import SwiftUI

/// Thẻ xem đường trước khi đi: km, giờ, pin đủ hay thiếu, ghé sạc ở đâu.
struct RouteCard: View {
    @Bindable var directions: Directions
    let onSettle: () -> Void
    let onClose: () -> Void
    let onRetry: () -> Void
    let onOpenGoogleMaps: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Text(directions.destination?.title ?? "")
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Spacer(minLength: 0)
                CloseButton(label: "Đóng chỉ đường", action: onClose)
            }
            switch directions.phase {
            case .locating: waiting("Đang tìm vị trí")
            case .asking: waiting("Đang tìm đường")
            case .ready: details
            case .failed(let text): failure(text)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 26))
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: 10) {
            ProgressView().tint(Theme.sub)
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.sub)
        }
        .frame(minHeight: 38)
    }

    @ViewBuilder
    private func failure(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundStyle(Theme.warning)
        HStack(spacing: 7) {
            Button("Thử lại", action: onRetry)
                .buttonStyle(PillButtonStyle(look: .main))
            Button("Google Maps", action: onOpenGoogleMaps)
                .buttonStyle(PillButtonStyle())
        }
    }

    @ViewBuilder
    private var details: some View {
        if let route = directions.route {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Wording.kilometers(route.kilometers))
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(directions.isOnFoot ? "đi bộ" : "chạy") \(Wording.hours(route.hours))\(route.usesFerry ? ", có phà" : "")")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
                if directions.redraw == .asking {
                    ProgressView().controlSize(.small).tint(Theme.sub)
                }
            }
        }
        if !directions.isOnFoot {
            battery
            if let verdict = directions.verdict { label(for: verdict) }
            stopList
        }
        Button("Bắt đầu") { directions.ride() }
            .buttonStyle(PillButtonStyle(look: .main))
            .disabled(directions.redraw == .asking)
    }

    private func label(for verdict: Battery.Verdict) -> some View {
        Label(Wording.verdict(verdict), systemImage: verdict.iconName)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(verdict.color)
            // Không thì VoiceOver đọc thêm tên hình dấu tích.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Wording.verdict(verdict))
            .accessibilityIdentifier("pin-du-hay-thieu")
    }

    private var battery: some View {
        PercentSlider(percent: $directions.percent)
            // Số pin đứng yên một chút mới vẽ lại đường, để đang kéo thì không hỏi máy chủ liên tục.
            .task(id: directions.percent) {
                try? await Task.sleep(for: .seconds(0.6))
                if !Task.isCancelled { onSettle() }
            }
    }

    @ViewBuilder
    private var stopList: some View {
        let stops = directions.stops
        if !stops.isEmpty || directions.plan.gap > 0 {
            VStack(alignment: .leading, spacing: 6) {
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
                ForEach(stops) { stop in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("Ghé sạc: \(stop.station.title)")
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        Text("sau \(Wording.kilometers(stop.kilometers))")
                            .foregroundStyle(Theme.sub)
                            .fixedSize()
                    }
                }
                if directions.plan.gap > 0 {
                    Text(stops.isEmpty
                        ? "Chưa có trạm đã lưu nào vừa tầm pin"
                        : "Đoạn \(Wording.kilometers(directions.plan.gap)) cuối chưa đủ trạm đã lưu")
                        .foregroundStyle(Theme.warning)
                }
                if directions.redraw == .failed {
                    Button("Chưa vẽ được đường rẽ vào trạm. Thử lại", action: onSettle)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.warning)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
            }
            .font(.system(size: 14))
        }
    }
}

/// Dấu X ở góc thẻ.
struct CloseButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, -12)
        .padding(.trailing, -12)
        .padding(.bottom, -10)
        .accessibilityLabel(label)
    }
}

/// Thanh gọn lúc đang chạy.
struct RideBar: View {
    @Bindable var directions: Directions
    let onEnd: () -> Void

    /// Ghé sạc xong thì số pin ước tính không còn đúng, chạm vào để kéo lại.
    @State private var isFixingPercent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                if let progress = directions.progress { summary(progress) }
                Spacer(minLength: 0)
                Button(action: onEnd) {
                    Text("Kết thúc")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .background(Color(hex: 0xc9343a), in: .capsule)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if let progress = directions.progress, !progress.hasArrived, !directions.isOnFoot { battery(progress) }
            if isFixingPercent { PercentSlider(percent: $directions.percent) }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 26))
        .animation(.smooth(duration: 0.25), value: isFixingPercent)
    }

    private func summary(_ progress: Directions.Progress) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(progress.hasArrived ? "Tới nơi rồi" : Wording.hours(progress.hoursLeft))
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Theme.ink)
            if !progress.hasArrived {
                TimelineView(.everyMinute) { now in
                    Text("\(Wording.kilometers(progress.kilometersLeft)) · đến \(arrival(progress, from: now.date))")
                }
                if let next = directions.nextStop {
                    Text("Ghé sạc sau \(Wording.kilometers(next.kilometers)): \(next.station.title)")
                        .lineLimit(1)
                }
            }
        }
        .font(.system(size: 14))
        .foregroundStyle(Theme.sub)
        .accessibilityElement(children: .combine)
        .padding(.bottom, progress.hasArrived || directions.isOnFoot ? 8 : 0)
    }

    private func battery(_ progress: Directions.Progress) -> some View {
        let gauge = directions.tracker.battery
        let stop = directions.nextStop
        let needed = stop?.kilometers ?? progress.kilometersLeft
        return Button { isFixingPercent.toggle() } label: {
            HStack(spacing: 6) {
                Text(Wording.batteryLeft(gauge, needed: needed, target: stop == nil ? "tới nơi" : "tới trạm"))
                    .multilineTextAlignment(.leading)
                Image(systemName: "slider.horizontal.3").accessibilityHidden(true)
            }
            .font(.system(size: 14))
            .foregroundStyle(
                gauge.kilometersLeft < needed ? Theme.danger
                    : gauge.kilometersLeft < needed + Battery.reserve ? Theme.warning : Theme.sub)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Chạm để sửa số pin")
    }

    private func arrival(_ progress: Directions.Progress, from now: Date) -> String {
        let date = now.addingTimeInterval(progress.hoursLeft * 3600)
        let time = date.formatted(Date.VerbatimFormatStyle(
            format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: .current, calendar: .current))
        guard !Calendar.current.isDate(date, inSameDayAs: now) else { return time }
        let day = Calendar.current.dateComponents([.day, .month], from: date)
        return "\(time) ngày \(day.day ?? 0)/\(day.month ?? 0)"
    }
}

/// Kéo chọn phần trăm pin, dùng ở thẻ chỉ đường và lúc đang ghi chuyến.
struct PercentSlider: View {
    @Binding var percent: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pin hiện có")
                Spacer()
                Text("\(percent)%").fontWeight(.semibold).foregroundStyle(Theme.ink)
            }
            .font(.system(size: 14))
            .foregroundStyle(Theme.sub)
            .accessibilityHidden(true)
            // Không đặt `step`: iOS 26 sẽ vẽ vạch cho từng nấc.
            Slider(value: Binding { Double(percent) } set: { percent = Int($0.rounded()) }, in: 0...100) {
                Text("Pin hiện có")
            }
            .tint(Theme.accent)
            .frame(minHeight: 44)
        }
        .keepsHorizontalDrag()
    }
}

/// Địa chỉ vừa tìm được, chưa phải trạm.
struct PlaceCard: View {
    let place: Place
    let onDirections: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.title)
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                if !place.subtitle.isEmpty {
                    Text(place.subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.sub)
                        .lineLimit(2)
                }
            }
            Button("Chỉ đường", action: onDirections)
                .buttonStyle(PillButtonStyle(look: .main))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 26))
    }
}

/// Chỗ xe đang đỗ, và đi bộ tới đó.
struct ParkingCard: View {
    let text: String
    let onWalk: () -> Void
    /// nil khi chưa ghép xe.
    let onHonk: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Xe đỗ ở đây")
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(text)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.sub)
                }
                Spacer(minLength: 0)
                CloseButton(label: "Đóng chỗ đỗ xe", action: onClose)
            }
            HStack(spacing: 7) {
                Button("Đi tới xe", action: onWalk)
                    .buttonStyle(PillButtonStyle(look: .main))
                if let onHonk {
                    Button("Hú còi", action: onHonk)
                        .buttonStyle(PillButtonStyle())
                        .frame(maxWidth: 120)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 26))
    }
}

private extension Battery.Verdict {
    var iconName: String {
        if case .enough = self { "checkmark.circle" } else { "exclamationmark.triangle" }
    }

    var color: Color {
        switch self {
        case .enough: Color(hex: 0x6ee787)
        case .tight: Theme.warning
        case .short: Theme.danger
        }
    }
}
