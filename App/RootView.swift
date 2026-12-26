import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    let map: StationMapController

    /// Vuốt ngang để chuyển tab. Nhả tay hay bị ngắt giữa chừng đều tự về 0.
    @GestureState(resetTransaction: Transaction(animation: .smooth(duration: 0.3)))
    private var drag: CGFloat = 0
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var isReadAloud
    /// Kéo trang xuống thì ẩn thanh tab cho rộng chỗ, kéo lên hoặc tới đáy thì hiện lại.
    @State private var isBarHidden = false
    @State private var bar = BarRules()
    /// Trang nào đang kéo xuống, chữ trôi lên tới chỗ đồng hồ của iPhone.
    @State private var scrolledPages: Set<AppTab> = []
    @State private var tripsSliders = SliderAreas()
    @State private var settingsSliders = SliderAreas()

    var body: some View {
        GeometryReader { screen in
            let width = screen.size.width
            ZStack {
                page(.bike, in: screen) { BikeDashboard(model: model) }
                page(.battery, in: screen) { BatteryScreen(model: model) }
                page(.trips, in: screen, sliders: tripsSliders) { TripsScreen(model: model) }
                page(.settings, in: screen, sliders: settingsSliders) {
                    SettingsScreen(model: model)
                }
                MapScreen(model: model, map: map)
                    // Bản đồ chưa vẽ kịp thì che luôn tab nằm dưới.
                    .background(Theme.background.ignoresSafeArea())
                    .shown(model.isMapShown)
                if !model.directions.isRiding {
                    VStack {
                        Spacer()
                        TabBar(selection: $model.tab, width: width - 32, isRecording: model.trips.isRecording)
                            .padding(.bottom, 4)
                            .offset(y: isBarHidden ? 110 : 0)
                            .opacity(isBarHidden ? 0 : 1)
                            .allowsHitTesting(!isBarHidden)
                            .animation(.smooth(duration: 0.3), value: isBarHidden)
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
            .animation(.smooth(duration: 0.3), value: model.openTripID)
            .animation(.smooth(duration: 0.25), value: model.directions.isRiding)
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: phase) {
            if phase == .active { model.powerNotice.clear() }
            model.setForeground(phase != .background)
        }
        .onChange(of: model.tab) { isBarHidden = false }
        .onChange(of: model.openSetting) { isBarHidden = false }
        .onChange(of: model.isMapShown, initial: true) { _, isShown in
            if !isShown { model.finishEditing() }
            map.setVisible(isShown)
        }
    }

    private func page(
        _ tab: AppTab, in screen: GeometryProxy, sliders: SliderAreas? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        let width = screen.size.width
        return content()
            .environment(\.sliderAreas, sliders)
            .onScrollGeometryChange(for: BarRule.Spot.self) {
                BarRule.Spot(
                    offset: $0.contentOffset.y + $0.contentInsets.top,
                    end: $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom - $0.containerSize.height)
            } action: { _, spot in
                if (spot.offset > 4) != scrolledPages.contains(tab) { scrolledPages.formSymmetricDifference([tab]) }
                let hides = bar.rules[tab, default: BarRule()].moved(to: spot)
                // Đang nghe đọc màn hình thì không ẩn, vì lúc đó không kéo trang bằng một ngón được.
                guard let hides, tab == model.tab, !(hides && isReadAloud), hides != isBarHidden else { return }
                isBarHidden = hides
            }
            .overlay(alignment: .top) {
                TopShade(height: screen.safeAreaInsets.top)
                    .opacity(scrolledPages.contains(tab) ? 1 : 0)
                    .animation(.smooth(duration: 0.2), value: scrolledPages)
            }
            .coordinateSpace(.named(SliderAreas.space))
            .offset(x: offset(of: tab, width: width))
            .simultaneousGesture(swipe(width: width, sliders: sliders))
            .accessibilityHidden(model.tab != tab)
    }

    private func offset(of tab: AppTab, width: CGFloat) -> CGFloat {
        CGFloat(index(of: tab) - index(of: model.page)) * width + drag
    }

    private func index(of tab: AppTab) -> Int {
        AppTab.pages.firstIndex(of: tab) ?? 0
    }

    /// Đang xem một mục trong Cài đặt thì vuốt phải là về danh mục, không chuyển tab.
    private var isInsideSetting: Bool { model.page == .settings && model.openSetting != nil }

    private func swipe(width: CGFloat, sliders: SliderAreas?) -> some Gesture {
        DragGesture(minimumDistance: 20)
            .updating($drag) { value, drag, _ in
                let move = value.translation
                guard !isInsideSetting, sliders?.contain(value.startLocation) != true else { return }
                guard drag != 0 || abs(move.width) > abs(move.height) * 1.2 else { return }
                let isFirst = model.page == AppTab.pages.first, isLast = model.page == AppTab.pages.last
                drag = min(max(move.width, isLast ? 0 : -width), isFirst ? 0 : width)
            }
            .onEnded { value in
                let move = value.translation
                guard sliders?.contain(value.startLocation) != true else { return }
                guard abs(move.width) > abs(move.height) * 1.2 else { return }
                if isInsideSetting {
                    if move.width > width * 0.2 { model.openSetting = nil }
                    return
                }
                let next = index(of: model.page) + (move.width > 0 ? -1 : 1)
                guard abs(move.width) > width * 0.3 || abs(value.predictedEndTranslation.width) > width * 0.6,
                      AppTab.pages.indices.contains(next) else { return }
                model.tab = AppTab.pages[next]
            }
    }
}

/// Che chữ trôi lên dưới giờ và pin của iPhone, mờ dần ở mép dưới.
private struct TopShade: View {
    let height: CGFloat

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.background, location: 0), .init(color: Theme.background.opacity(0.92), location: 0.7),
                .init(color: Theme.background.opacity(0), location: 1),
            ],
            startPoint: .top, endPoint: .bottom)
            .frame(height: height + 12)
            .offset(y: -height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Mỗi trang nhớ riêng đang kéo tới đâu. Để trong class cho khỏi vẽ lại màn hình theo từng nhịp kéo.
@MainActor
private final class BarRules {
    var rules: [AppTab: BarRule] = [:]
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

/// Thanh tab nổi tự vẽ, vì thanh có sẵn của iOS 26 không tô riêng màu cho icon chưa chọn.
struct TabBar: View {
    @Binding var selection: AppTab
    /// Dài bằng các thẻ trên màn hình.
    let width: CGFloat
    /// Chấm đỏ trên icon Hành trình khi đang ghi chuyến.
    var isRecording = false

    private static let inset: CGFloat = 4
    private var itemWidth: CGFloat { max(width - Self.inset * 2, 0) / CGFloat(AppTab.allCases.count) }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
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
                        .frame(width: itemWidth, height: 44)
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
                .frame(width: itemWidth)
                .offset(x: CGFloat(selection.rawValue) * itemWidth)
        }
        .padding(Self.inset)
        .glassEffect(.regular.tint(Theme.glass).interactive(), in: .capsule)
        .animation(.spring(duration: 0.35, bounce: 0.2), value: selection)
        // Kéo ngón tay trên thanh thì ô sáng chạy theo.
        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { value in
            guard itemWidth > 0 else { return }
            let index = Int(((value.location.x - Self.inset) / itemWidth).rounded(.down))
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
        case .map: "Bản đồ"
        case .trips: "Hành trình"
        case .settings: "Cài đặt"
        }
    }

    var iconName: String {
        switch self {
        case .bike: "icon-xe"
        case .battery: "icon-pin"
        case .map: "icon-ban-do"
        case .trips: "icon-hanh-trinh"
        case .settings: "icon-cai-dat"
        }
    }

    var color: Color {
        switch self {
        case .bike: Theme.bikeOrange
        case .battery: Theme.accent
        case .map: Theme.mapBlue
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
