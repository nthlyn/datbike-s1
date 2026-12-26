import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @Bindable var model: AppModel

    @State private var exporting: BackupDocument?
    @State private var importing = false
    @State private var pending: Backup?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                Text("Cài đặt")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 32)

                if let problem = model.loadProblem {
                    Text("\(problem) Danh sách đang thấy là danh sách có sẵn, app chưa ghi đè gì lên file cũ. Nhập file sao lưu để dùng tiếp.")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.danger)
                        .card()
                }

                heading("Cảnh báo")
                SpeedWarningCard(warning: model.tracker.warning)

                heading("Giọng đọc")
                VoiceCard(speaker: model.tracker.speaker)

                heading("Dữ liệu")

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

                DemoNote(text: "Mục Tự động là của xe demo, chưa chạy thật. Báo bật tắt và xi nhan chạy thật khi đọc được đồng hồ xe.") {}
                    .padding(.top, 12)
                heading("Tự động")
                AutomationCard(bike: model.bike)

                heading("Báo qua điện thoại")
                AlertsCard(notice: model.powerNotice, blinker: model.blinker)

                heading("Xe")
                row("Firmware") {
                    Text(firmware)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.sub)
                }
                .card(radius: 22)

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
                .padding(.top, 14)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 80)
        }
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

    private var firmware: String {
        guard model.link.isOn else { return "\(DemoBike.firmware) (xe demo)" }
        return model.link.telemetry.info?.firmware ?? "Chưa đọc được"
    }

    private var question: String {
        let stations = "Thay \(model.book.stations.count) trạm đang có bằng \(pending?.stations.stations.count ?? 0) trạm trong file?"
        let trips = model.trips.newOnes(in: pending?.trips).count
        return trips > 0 ? "\(stations) Thêm \(trips) chuyến đi chưa có trên máy." : stations
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.sub)
            .padding(.top, 12)
            .padding(.horizontal, 6)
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

/// Tự bật khi lại gần, tự tắt khi đi xa, gần xa là chừng nào, và tự ghi hành trình.
private struct AutomationCard: View {
    @Bindable var bike: Bike

    private var needsDistance: Bool { bike.turnsOnNearby || bike.turnsOffFarAway }

    var body: some View {
        VStack(spacing: 9) {
            power
            SettingToggle(title: "Tự ghi hành trình", isOn: $bike.recordsTrips)
                .card(radius: 22)
        }
        .animation(.smooth(duration: 0.2), value: needsDistance)
    }

    private var power: some View {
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
