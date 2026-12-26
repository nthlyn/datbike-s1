import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    let map: StationMapController

    /// Vuốt ngang để chuyển tab. Nhả tay hay bị ngắt giữa chừng đều tự về 0.
    @GestureState(resetTransaction: Transaction(animation: .smooth(duration: 0.3)))
    private var drag: CGFloat = 0
    @Environment(\.scenePhase) private var phase
    @State private var tripsSliders = SliderAreas()
    @State private var settingsSliders = SliderAreas()

    var body: some View {
        GeometryReader { screen in
            let width = screen.size.width
            ZStack {
                page(.bike, width: width) { BikeDashboard(model: model) }
                page(.battery, width: width) { BatteryScreen(model: model) }
                page(.trips, width: width, sliders: tripsSliders) {
                    ZStack(alignment: .top) {
                        TripsScreen(model: model).shown(model.section == .list)
                        MapScreen(model: model, map: map).shown(model.section == .map)
                        if !model.directions.isRiding {
                            SectionPicker(selection: $model.section)
                                .padding(.horizontal, 16)
                                .padding(.top, 5)
                                .transition(.opacity)
                        }
                    }
                }
                page(.settings, width: width, sliders: settingsSliders) {
                    SettingsScreen(model: model)
                }
                if !model.directions.isRiding {
                    VStack {
                        Spacer()
                        TabBar(selection: $model.tab, isRecording: model.trips.isRecording) {
                            model.section = .list
                        }
                            .padding(.bottom, 4)
                    }
                    .ignoresSafeArea(.keyboard)
                    .transition(.opacity)
                }
                if let trip = model.trips.trip(model.openTripID) {
                    TripDetail(log: model.trips, trip: trip) { model.openTripID = nil }
                        .transition(.move(edge: .trailing))
                        .zIndex(1)
                }
                VStack {
                    if let toast = model.toast {
                        ToastView(toast: toast) { model.toast = nil }
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Spacer()
                }
                .padding(.top, 8)
                .zIndex(2)
                .animation(.smooth(duration: 0.25), value: model.toast?.id)
            }
            .animation(.smooth(duration: 0.3), value: model.tab)
            .animation(.smooth(duration: 0.2), value: model.section)
            .animation(.smooth(duration: 0.3), value: model.openTripID)
            .animation(.smooth(duration: 0.25), value: model.directions.isRiding)
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: phase) {
            if phase == .active { model.powerNotice.clear() }
            model.link.setForeground(phase != .background)
        }
        .onChange(of: model.isMapShown, initial: true) { _, isShown in
            if !isShown { model.finishEditing() }
            map.setVisible(isShown)
        }
    }

    private func page(
        _ tab: AppTab, width: CGFloat, sliders: SliderAreas? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        content()
            .environment(\.sliderAreas, sliders)
            .coordinateSpace(.named(SliderAreas.space))
            .offset(x: offset(of: tab, width: width))
            .simultaneousGesture(
                swipe(width: width, sliders: sliders),
                including: tab == .trips && model.section == .map ? .subviews : .all)
            .accessibilityHidden(model.tab != tab)
    }

    private func offset(of tab: AppTab, width: CGFloat) -> CGFloat {
        CGFloat(tab.rawValue - model.tab.rawValue) * width + drag
    }

    private func swipe(width: CGFloat, sliders: SliderAreas?) -> some Gesture {
        DragGesture(minimumDistance: 20)
            .updating($drag) { value, drag, _ in
                let move = value.translation
                guard sliders?.contain(value.startLocation) != true else { return }
                guard drag != 0 || abs(move.width) > abs(move.height) * 1.2 else { return }
                let isFirst = model.tab == AppTab.allCases.first, isLast = model.tab == AppTab.allCases.last
                drag = min(max(move.width, isLast ? 0 : -width), isFirst ? 0 : width)
            }
            .onEnded { value in
                let move = value.translation
                guard sliders?.contain(value.startLocation) != true else { return }
                guard abs(move.width) > abs(move.height) * 1.2 else { return }
                guard abs(move.width) > width * 0.3 || abs(value.predictedEndTranslation.width) > width * 0.6,
                      let next = AppTab(rawValue: model.tab.rawValue + (move.width > 0 ? -1 : 1)) else { return }
                model.tab = next
            }
    }
}

/// Chỗ của các thanh kéo ngang trong một tab. Kéo từ đó là chỉnh số, không phải vuốt chuyển tab.
@MainActor
final class SliderAreas {
    nonisolated static let space = "trang"

    var frames: [Namespace.ID: CGRect] = [:]

    func contain(_ point: CGPoint) -> Bool {
        frames.values.contains { $0.contains(point) }
    }
}

extension EnvironmentValues {
    @Entry var sliderAreas: SliderAreas?
}

private struct KeepsDrag: ViewModifier {
    @Environment(\.sliderAreas) private var areas
    @Namespace private var id

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(SliderAreas.space))
            } action: {
                areas?.frames[id] = $0
            }
            .onDisappear { areas?.frames[id] = nil }
    }
}

extension View {
    /// Dùng cho thanh kéo ngang, để kéo nó thì không chuyển tab theo.
    func keepsHorizontalDrag() -> some View { modifier(KeepsDrag()) }

    /// Vẫn giữ màn hình đang ẩn, để bản đồ khỏi phải tải lại.
    fileprivate func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0).allowsHitTesting(isShown).accessibilityHidden(!isShown)
    }
}

/// Hai tab nhỏ ở đầu tab Hành trình.
struct SectionPicker: View {
    @Binding var selection: TripsSection

    /// Chỗ phải chừa ở đầu màn hình bên dưới.
    static let height: CGFloat = 52

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TripsSection.allCases, id: \.self) { section in
                let isSelected = selection == section
                Button { selection = section } label: {
                    HStack(spacing: 7) {
                        Image(section.iconName)
                            .resizable()
                            .frame(width: 17, height: 17)
                            .foregroundStyle(section.color)
                            .accessibilityHidden(true)
                        Text(section.label)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isSelected ? Theme.ink : Theme.sub)
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background {
                        if isSelected {
                            Capsule().fill(LinearGradient(
                                colors: [section.color.opacity(0.42), section.color.opacity(0.16)],
                                startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    }
                    .padding(.vertical, 5)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .background {
            Color.clear
                .glassEffect(.regular.tint(Theme.glass).interactive(), in: .capsule)
                .padding(.vertical, 2)
        }
    }
}

extension TripsSection {
    var label: String {
        switch self {
        case .list: "Chuyến đi"
        case .map: "Bản đồ"
        }
    }

    var iconName: String {
        switch self {
        case .list: "icon-hanh-trinh"
        case .map: "icon-ban-do"
        }
    }

    var color: Color {
        switch self {
        case .list: Theme.tripYellow
        case .map: Theme.mapBlue
        }
    }
}

/// Thanh tab nổi tự vẽ, vì thanh có sẵn của iOS 26 không tô riêng màu cho icon chưa chọn.
struct TabBar: View {
    @Binding var selection: AppTab
    /// Chấm đỏ trên icon Hành trình khi đang ghi chuyến.
    var isRecording = false
    /// Bấm lại icon của tab đang mở.
    var onReselect: () -> Void = {}

    private let itemSize = CGSize(width: 66, height: 44)

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    if selection == tab { onReselect() } else { selection = tab }
                } label: {
                    Image(tab.iconName)
                        .resizable()
                        .frame(width: 22, height: 22)
                        .scaleEffect(selection == tab ? 1.08 : 1)
                        .foregroundStyle(tab.color)
                        .overlay(alignment: .topTrailing) {
                            if tab == .trips, isRecording {
                                Circle().fill(Theme.recording).frame(width: 9, height: 9).offset(x: 6, y: -3)
                            }
                        }
                        .frame(width: itemSize.width, height: itemSize.height)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .trips && isRecording ? "\(tab.label), đang ghi" : tab.label)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .background(alignment: .leading) {
            Capsule()
                .fill(LinearGradient(
                    colors: [selection.color.opacity(0.42), selection.color.opacity(0.16)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: itemSize.width)
                .offset(x: CGFloat(selection.rawValue) * itemSize.width)
        }
        .padding(4)
        .glassEffect(.regular.tint(Theme.glass).interactive(), in: .capsule)
        .animation(.spring(duration: 0.35, bounce: 0.2), value: selection)
        // Kéo ngón tay trên thanh thì ô sáng chạy theo.
        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { value in
            let index = Int(((value.location.x - 4) / itemSize.width).rounded(.down))
            if let tab = AppTab(rawValue: min(max(index, 0), AppTab.allCases.count - 1)), tab != selection {
                selection = tab
            }
        })
    }
}

extension AppTab {
    var label: String {
        switch self {
        case .bike: "Xe"
        case .battery: "Pin"
        case .trips: "Hành trình"
        case .settings: "Cài đặt"
        }
    }

    var iconName: String {
        switch self {
        case .bike: "icon-xe"
        case .battery: "icon-pin"
        case .trips: "icon-hanh-trinh"
        case .settings: "icon-cai-dat"
        }
    }

    var color: Color {
        switch self {
        case .bike: Theme.bikeOrange
        case .battery: Theme.accent
        case .trips: Theme.tripYellow
        case .settings: Theme.settingsPurple
        }
    }
}

struct ToastView: View {
    let toast: Toast
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(toast.text)
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
            if let title = toast.actionTitle, let action = toast.action {
                Button(title) {
                    onDone()
                    action()
                }
                .buttonStyle(.plain)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .glassEffect(.regular.tint(Color(hex: 0x14261c).opacity(0.85)), in: .capsule)
        .padding(.horizontal, 16)
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(toast.action == nil ? 2.5 : 6))
            if !Task.isCancelled { onDone() }
        }
    }
}
