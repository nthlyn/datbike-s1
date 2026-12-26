import SwiftUI
import UniformTypeIdentifiers

/// Các mục trong Cài đặt. Hay dùng thì ở trên, làm một lần rồi thôi thì ở dưới.
enum SettingsSection: CaseIterable {
    case smartKey, connection, alerts, data, voice, about

    var title: String {
        switch self {
        case .smartKey: "SmartKey"
        case .connection: "Kết nối xe"
        case .alerts: "Thông báo và cảnh báo"
        case .data: "Hành trình và dữ liệu"
        case .voice: "Giọng đọc"
        case .about: "Về app"
        }
    }

    @ViewBuilder
    fileprivate var icon: some View {
        switch self {
        case .smartKey: Image(systemName: "key")
        case .connection: Image("icon-xe-may").resizable().frame(width: 24, height: 24)
        case .alerts: Image(systemName: "bell")
        case .data: Image(systemName: "folder")
        case .voice: Image(systemName: "speaker.wave.2")
        case .about: Image(systemName: "info.circle")
        }
    }
}

/// Danh mục các mục cài đặt, bấm vào mục nào thì mở mục đó.
struct SettingsScreen: View {
    @Bindable var model: AppModel

    @State private var exporting: BackupDocument?
    @State private var importing = false
    @State private var pending: Backup?

    private static let top: CGFloat = 12
    /// Chừa chỗ cho thanh tab.
    private static let bottom: CGFloat = 70

    var body: some View {
        ScrollView {
            ZStack(alignment: .top) {
                if let section = model.openSetting {
                    VStack(alignment: .leading, spacing: 9) {
                        titleBar(of: section)
                        content(of: section)
                    }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    list
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, Self.top)
            .padding(.bottom, Self.bottom)
        }
        .animation(.smooth(duration: 0.3), value: model.openSetting)
        .scrollBounceBehavior(.basedOnSize)
        .screenBackground(tint: 0x1d2a33, from: UnitPoint(x: 0.1, y: 0))
        .confirmationDialog(
            question,
            isPresented: Binding { pending != nil } set: { if !$0 { pending = nil } },
            titleVisibility: .visible,
            presenting: pending
        ) { book in
            Button("Thay hết", role: .destructive) { model.replaceAll(with: book) }
            Button("Thôi", role: .cancel) {}
        }
    }

    // MARK: Danh mục

    private var list: some View {
        let margins = Self.top + Self.bottom, least: CGFloat = model.loadProblem == nil ? 510 : 670
        return VStack(alignment: .leading, spacing: 9) {
            Text("Cài đặt")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(minHeight: 32)
            if let problem = model.loadProblem {
                Text("\(problem) Danh sách đang thấy là danh sách có sẵn, app chưa ghi đè gì lên file cũ. Vào Hành trình và dữ liệu, nhập file sao lưu để dùng tiếp.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .card()
            }
            heading("Xe").padding(.top, 2)
            rows([.smartKey, .connection])
            heading("App").padding(.top, 9)
            rows([.alerts, .data, .voice, .about])
        }
        // Các mục giãn đều cho lấp từ tiêu đề xuống thanh tab. Máy nhỏ quá thì kéo trang.
        .containerRelativeFrame(.vertical, alignment: .top) { height, _ in max(height - margins, least) }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.sub)
            .padding(.horizontal, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func rows(_ sections: [SettingsSection]) -> some View {
        ForEach(sections, id: \.self) { section in
            Button { model.openSetting = section } label: {
                SectionRow(section: section, detail: detail(of: section))
            }
            .buttonStyle(TapButtonStyle())
            .accessibilityLabel(section.title)
            .accessibilityValue(detail(of: section))
        }
    }

    private func detail(of section: SettingsSection) -> String {
        switch section {
        case .smartKey:
            switch (model.bike.turnsOnNearby, model.bike.turnsOffFarAway) {
            case (true, true): "Bật khi gần, tắt khi xa"
            case (true, false): "Chỉ bật khi lại gần"
            case (false, true): "Chỉ tắt khi đi xa"
            case (false, false): "Đang tắt"
            }
        case .connection:
            model.hasRealBike
                ? "Quantum S1, \(model.link.label.lowercased())" : "Xe demo, \(model.bike.state.label.lowercased())"
        case .alerts: "Quá tốc độ, bật tắt xe, xi nhan"
        case .data: "Tự ghi chuyến, sao lưu"
        case .voice:
            switch model.tracker.speaker.pack.state {
            case .missing: "Quỳnh Như, chưa tải"
            case .downloading: "Quỳnh Như, đang tải"
            case .ready: "Quỳnh Như"
            case .failed: "Quỳnh Như, tải bị lỗi"
            }
        case .about: "Bản \(AppVersion.version), nguồn bản đồ"
        }
    }

    // MARK: Từng mục

    private func titleBar(of section: SettingsSection) -> some View {
        HStack(spacing: 8) {
            RoundButton(icon: "chevron.left", label: "Về Cài đặt") { model.openSetting = nil }
                .padding(.leading, -3)
            Text(section.title)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.vertical, -6)
    }

    @ViewBuilder
    private func content(of section: SettingsSection) -> some View {
        switch section {
        case .smartKey:
            SmartKeyCard(bike: model.bike)
            DemoNote(text: "SmartKey đang là của xe demo, chưa chạy thật.") {}
        case .connection:
            ConnectionCard(model: model)
        case .alerts:
            SpeedWarningCard(warning: model.tracker.warning)
            AlertsCard(notice: model.powerNotice, blinker: model.blinker)
            DemoNote(text: "Báo bật tắt và xi nhan chạy thật khi đọc được đồng hồ xe.") {}
        case .data:
            RecordCard(bike: model.bike)
            dataCard
        case .voice:
            VoiceCard(speaker: model.tracker.speaker)
        case .about:
            about
        }
    }

    private var dataCard: some View {
        VStack(spacing: 0) {
            row("Trạm sạc đã lưu") {
                Text("\(model.book.stations.count)")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            if !model.trips.trips.isEmpty {
                separator
                row("Chuyến đi đã lưu") {
                    Text("\(model.trips.trips.count)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
            }
            separator
            row("Sao lưu") {
                link("Xuất file", action: startExport)
                    .fileExporter(
                        isPresented: Binding { exporting != nil } set: { if !$0 { exporting = nil } },
                        document: exporting,
                        contentType: .json,
                        defaultFilename: Self.fileName(for: .now),
                        onCompletion: finishExport)
            }
            separator
            row("Khôi phục") {
                link("Nhập file") { importing = true }
                    .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: readFile)
            }
            if model.canUndoImport {
                separator
                row("Lần nhập trước") {
                    link("Hoàn tác", action: model.undoImport)
                }
            }
        }
        .card()
    }

    private var about: some View {
        VStack(spacing: 4) {
            Text("Bản \(AppVersion.version), build \(AppVersion.build)")
            Text("Bản đồ: [OpenFreeMap](https://openfreemap.org) © [OpenMapTiles](https://www.openmaptiles.org/)")
            Text("Tìm đường: [Valhalla](https://github.com/valhalla/valhalla), máy chủ [FOSSGIS](https://www.fossgis.de)")
            Text("Tìm địa chỉ: [Nominatim](https://nominatim.org)")
            Text("Giọng đọc: [KorvaTTS](https://huggingface.co/dogenthq/KorvaTTS)")
            Text("Dữ liệu từ [OpenStreetMap](https://www.openstreetmap.org/copyright)")
        }
        .font(.system(size: 14))
        .foregroundStyle(Theme.sub)
        .tint(Theme.accent)
        .frame(maxWidth: .infinity)
    }

    private var question: String {
        let stations = "Thay \(model.book.stations.count) trạm đang có bằng \(pending?.stations.stations.count ?? 0) trạm trong file?"
        let trips = model.trips.newOnes(in: pending?.trips).count
        return trips > 0 ? "\(stations) Thêm \(trips) chuyến đi chưa có trên máy." : stations
    }

    private var separator: some View { CardSeparator() }

    private func row(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            trailing()
        }
        .frame(minHeight: 46)
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: Xuất và nhập

    private static func fileName(for date: Date) -> String {
        "datbike-s1-" + date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    private func startExport() {
        Task {
            do {
                exporting = BackupDocument(data: try await model.backupData())
            } catch {
                model.toast = Toast(text: "Chưa xuất được: \(error.localizedDescription)")
            }
        }
    }

    private func finishExport(_ result: Result<URL, any Error>) {
        switch result {
        case .success:
            model.toast = Toast(text: "Đã lưu file")
        case .failure(let error):
            model.toast = Toast(text: "Chưa xuất được: \(error.localizedDescription)")
        }
    }

    private func readFile(_ result: Result<URL, any Error>) {
        Task {
            do {
                pending = try await model.readBackup(result.get())
            } catch {
                model.toast = Toast(text: error.localizedDescription)
            }
        }
    }
}

private struct SectionRow: View {
    let section: SettingsSection
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            section.icon
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 42, height: 42)
                .background(Theme.accent.opacity(0.12), in: .rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.sub)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.sub)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 60, maxHeight: 92)
        .background(Theme.card, in: .rect(cornerRadius: 26))
        .overlay { RoundedRectangle(cornerRadius: 26).stroke(Theme.line) }
    }
}

/// Một công tắc và mức tốc độ. Tắt thì giấu phần chọn mức.
private struct SpeedWarningCard: View {
    @Bindable var warning: SpeedWarning

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingToggle(title: "Quá tốc độ", isOn: $warning.isOn)
            if warning.isOn {
                CardSeparator()
                Text("Nhắc khi vượt \(warning.limit) km/h")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 12)
                ChoiceBar(
                    choices: SpeedAlarm.limits, selection: $warning.limit, label: { "\($0)" },
                    spokenLabel: { "\($0) km/h" })
                .padding(.top, 8)
                .padding(.bottom, 8)
            }
        }
        .card()
        .animation(.smooth(duration: 0.2), value: warning.isOn)
    }
}

/// Tự bật khi lại gần, tự tắt khi đi xa, và gần xa là chừng nào.
private struct SmartKeyCard: View {
    @Bindable var bike: Bike

    private var needsDistance: Bool { bike.turnsOnNearby || bike.turnsOffFarAway }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingToggle(title: "Bật xe khi lại gần", isOn: $bike.turnsOnNearby)
            CardSeparator()
            SettingToggle(title: "Tắt xe khi đi xa", isOn: $bike.turnsOffFarAway)
            if needsDistance {
                CardSeparator()
                Text("Khoảng cách")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 12)
                ChoiceBar(choices: Bike.Distance.allCases, selection: $bike.distance, label: \.label)
                    .padding(.vertical, 8)
            }
        }
        .card()
        .animation(.smooth(duration: 0.2), value: needsDistance)
    }
}

private struct RecordCard: View {
    @Bindable var bike: Bike

    var body: some View {
        SettingToggle(title: "Tự ghi hành trình", isOn: $bike.recordsTrips).card(radius: 22)
    }
}

/// Xe vừa bật, vừa tắt, hay đang xi nhan thì điện thoại báo.
private struct AlertsCard: View {
    let notice: PowerNotice
    @Bindable var blinker: Blinker

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingToggle(title: "Báo khi xe bật hoặc tắt", isOn: reportsPower)
            CardSeparator()
            SettingToggle(title: "Tiếng xi nhan", isOn: $blinker.makesSound)
            CardSeparator()
            SettingToggle(title: "Rung khi xi nhan", isOn: $blinker.vibrates)
        }
        .card()
    }

    private var reportsPower: Binding<Bool> {
        Binding { notice.isOn } set: { on in Task { await notice.turn(on: on) } }
    }
}

struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
