import SwiftUI

/// Tab Hành trình: nút ghi, số đang chạy, và danh sách các chuyến.
struct TripsScreen: View {
    let model: AppModel
    @Environment(\.openURL) private var openURL

    private var log: TripLog { model.trips }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                Text("Hành trình")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 32)
                recordButton
                if let recorder = log.recorder {
                    LiveTripCard(recorder: recorder, tracker: model.tracker, onFixPercent: log.percentCorrected)
                }
                if log.trips.isEmpty, log.sample == nil, !log.isRecording {
                    Text("Chưa có chuyến nào")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.sub)
                        .frame(minHeight: 40)
                        .card(radius: 22)
                }
                ForEach(log.trips + [log.sample].compactMap(\.self)) { trip in
                    TripRow(trip: trip, isSample: trip.id == log.sample?.id)
                        // Không dùng Button: vuốt ngang để chuyển tab mà nhả tay trên dòng này thì sẽ mở nhầm chuyến.
                        .onTapGesture { model.openTripID = trip.id }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 80)
        }
        .scrollBounceBehavior(.basedOnSize)
        .screenBackground(tint: 0x33301a, from: UnitPoint(x: 0.8, y: 0))
        .animation(.smooth(duration: 0.25), value: log.isRecording)
        .animation(.smooth(duration: 0.25), value: log.trips.count)
        .animation(.smooth(duration: 0.25), value: log.sample == nil)
    }

    private var recordButton: some View {
        Button(action: toggleRecording) {
            HStack(spacing: 10) {
                Circle()
                    .fill(Theme.recording)
                    .frame(width: 10, height: 10)
                    .background(Circle().fill(Theme.recording.opacity(0.25)).padding(-4))
                    .accessibilityHidden(true)
                Text(log.isRecording ? "Đang ghi, bấm để dừng" : "Ghi chuyến mới")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .glassEffect(
                .regular.tint(log.isRecording ? Theme.recording.opacity(0.35) : Theme.glass).interactive(), in: .capsule)
            .padding(.vertical, 3)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func toggleRecording() {
        if log.isRecording { return log.stopRecording() }
        guard model.tracker.requestPermission() else {
            model.toast = Toast(text: "Chưa cho app xem vị trí", actionTitle: "Mở Cài đặt") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            return
        }
        log.startRecording()
    }
}

/// Số đang chạy. Pin là ước tính, thấy lệch với đồng hồ xe thì kéo lại.
private struct LiveTripCard: View {
    let recorder: TripRecorder
    let tracker: RideTracker
    let onFixPercent: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if recorder.hasSignal {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    figure("\(Int(recorder.meter.speed.rounded())) km/h", "tốc độ")
                    figure(Wording.kilometers(recorder.meter.kilometers), "quãng đường")
                    figure(Wording.hours(recorder.meter.hours), "thời gian chạy")
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.sub)
                    Text("Đang chờ GPS").font(.system(size: 15)).foregroundStyle(Theme.sub)
                }
                .frame(minHeight: 38)
            }
            CardSeparator()
            Text(Wording.rangeLeft(tracker.battery))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tracker.battery.kilometersLeft < Battery.reserve ? Theme.warning : Theme.ink)
                .accessibilityIdentifier("pin-uoc-tinh")
            PercentSlider(percent: Binding { tracker.percent } set: {
                tracker.percent = $0
                onFixPercent()
            })
        }
        .padding(.vertical, 6)
        .card()
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct TripRow: View {
    let trip: Trip
    let isSample: Bool

    var body: some View {
        HStack(spacing: 12) {
            TripShape(points: trip.outline)
                .stroke(Theme.tripYellow, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                .padding(8)
                .frame(width: 54, height: 54)
                .background(Color(hex: 0x14241b), in: .rect(cornerRadius: 16))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(Wording.tripTitle(trip))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(Wording.tripDay(trip) + (isSample ? " · chuyến mẫu" : ""))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
                Text(Wording.kilometers(trip.kilometers))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Theme.card, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(Theme.line) }
        .contentShape(.rect(cornerRadius: 22))
    }
}

/// Hình nhỏ của đường đã đi, vừa khít ô vuông.
struct TripShape: Shape {
    let points: [GeoPoint]

    func path(in rect: CGRect) -> Path {
        let latitudes = points.map(\.latitude), longitudes = points.map(\.longitude)
        guard points.count > 1, let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return Path() }
        let squeeze = cos((south + north) / 2 * .pi / 180)
        let width = (east - west) * squeeze, height = north - south
        let scale = min(rect.width / max(width, 1e-6), rect.height / max(height, 1e-6))
        var path = Path()
        path.addLines(points.map { point in
            CGPoint(
                x: rect.midX + ((point.longitude - west) * squeeze - width / 2) * scale,
                y: rect.midY - ((point.latitude - south) - height / 2) * scale)
        })
        return path
    }
}
