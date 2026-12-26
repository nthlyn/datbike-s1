import CoreLocation
import Observation
import SwiftUI

enum AppTab: Int, CaseIterable {
    case bike, battery, map, trips, settings

    /// Các tab vuốt qua lại được. Bản đồ phải bấm mới vào, vì kéo trên bản đồ là dời bản đồ.
    static let pages = allCases.filter { $0 != .map }
}

struct Toast: Identifiable {
    let id = UUID()
    let text: String
    var actionTitle: String?
    var action: (@MainActor () -> Void)?
}

@MainActor
@Observable
final class AppModel {
    private(set) var book = StationBook()
    /// Khác nil khi file trên máy đọc không được. Lúc đó app chỉ cho xem, không ghi đè lên file.
    private(set) var loadProblem: String?
    private(set) var canUndoImport = false

    var tab = AppTab.trips {
        didSet {
            if tab != .map { page = tab }
            // Đang ở Cài đặt mà bấm lại tab này thì về danh mục.
            if tab == .settings, oldValue == .settings { openSetting = nil }
        }
    }
    /// Tab đang nằm dưới bản đồ, hoặc chính là tab đang mở.
    private(set) var page = AppTab.trips
    var isMapShown: Bool { tab == .map }
    /// Mục đang mở trong Cài đặt. Nil là đang ở danh mục.
    var openSetting: SettingsSection?
    var selectedID: Station.ID?
    /// Bản đang sửa trong thẻ trạm, chưa lưu.
    var draft: Station?
    var toast: Toast?
    /// Địa chỉ vừa tìm được. Có địa chỉ thì không có trạm đang chọn, và ngược lại.
    private(set) var place: Place?
    private var isParkingOpen = false
    /// Chỗ đỗ xe đang mở thẻ. Cũng không đi cùng trạm hay địa chỉ đang chọn.
    var openParking: Parking? { isParkingOpen && !trips.isRecording ? tracker.parking : nil }
    /// Chuyến đang mở chi tiết.
    var openTripID: Trip.ID?

    let tracker: RideTracker
    let directions: Directions
    let trips: TripLog
    /// Xe demo. Nối xe thật thì màn hình dùng `link`.
    let bike = Bike()
    let link = BikeLink(radio: AppModel.radio())
    /// Đang nối, hay đã từng nối xe thật. Chưa có thì mục Kết nối xe là của xe demo.
    var hasRealBike: Bool { link.isOn || link.saved != nil }
    let blinker = Blinker()
    let balance = BalanceReminder()
    let powerNotice = PowerNotice()

    private let storage: StationStorage

    var selected: Station? { book.station(selectedID) }

    init() {
        let folder = URL.applicationSupportDirectory.appending(path: "DuLieu", directoryHint: .isDirectory)
        let tracker = RideTracker()
        storage = StationStorage(directory: folder)
        self.tracker = tracker
        directions = Directions(tracker: tracker)
        trips = TripLog(directory: folder.appending(path: "chuyen", directoryHint: .isDirectory), tracker: tracker)
        trips.say = { [weak self] in self?.toast = $0 }
        bike.say = { [weak self] in self?.toast = $0 }
        bike.turnSignalChanged = { [weak self] in self?.blinker.follow($0) }
        bike.powerChanged = { [weak self] in self?.powerNotice.report(isBikeOn: $0, from: "Xe demo") }
        link.say = { [weak self] in self?.toast = Toast(text: $0) }
        link.turnChanged = { [weak self] in self?.blinker.follow($0) }
        link.powerChanged = { [weak self] in self?.powerNotice.report(isBikeOn: $0, from: "Quantum S1") }
        balance.say = { [weak self] in self?.toast = $0 }
        powerNotice.say = { [weak self] in self?.toast = $0 }
        Notifications.start()
        if let message = trips.openingMessage { toast = Toast(text: message) }

        let builtIn = Self.builtInStations()
        do {
            var loaded: StationBook
            var needsSave = false
            switch try storage.load() {
            case .firstLaunch:
                loaded = StationBook()
            case .book(let book):
                loaded = book
            case .recovered(let book):
                loaded = book
                needsSave = true
                toast = Toast(text: "File trạm bị lỗi, đã lấy lại bản ngay trước đó")
            }
            let before = loaded
            loaded.merge(builtIn: builtIn)
            if needsSave || loaded != before { try storage.save(loaded) }
            book = loaded
        } catch {
            book = StationBook(builtIn: builtIn)
            loadProblem = error.localizedDescription
        }
        canUndoImport = storage.bookBeforeImport() != nil
        link.resume()
    }

    private static func radio() -> any BikeRadio {
        #if DEBUG
        if let scene = UserDefaults.standard.string(forKey: "xe-gia") { return FakeRadio(scene: scene) }
        #endif
        return PhoneRadio()
    }

    private static func builtInStations() -> [Station] {
        guard let url = Bundle.main.url(forResource: "tram_sac", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let stations = try? JSONDecoder().decode([Station].self, from: data)
        else {
            assertionFailure("Thiếu tram_sac.json trong app")
            return []
        }
        return stations
    }

    // MARK: Xe

    func connectBike() {
        // Xe demo đang chớp xi nhan thì tắt, kẻo tưởng xe thật.
        bike.signal(nil)
        link.start()
    }

    func setForeground(_ isForeground: Bool) {
        link.setForeground(isForeground)
        bike.setForeground(isForeground)
    }

    func honk() {
        guard link.isOn else { return bike.honk() }
        guard link.canHonk else {
            toast = Toast(text: "Chưa nối được xe")
            return
        }
        Task { await link.honk() }
    }

    // MARK: Chọn và sửa trạm

    func select(_ id: Station.ID?) {
        place = nil
        isParkingOpen = false
        guard id != selectedID else { return }
        finishEditing()
        selectedID = id
    }

    func select(_ found: Place) {
        select(nil)
        place = found
    }

    func showParking() {
        select(nil)
        isParkingOpen = true
    }

    /// Từ tab khác nhảy thẳng tới chỗ đỗ xe trên bản đồ. Trả về false khi chưa có chỗ nào để xem.
    func goToParking() -> Bool {
        guard tracker.parking != nil, !trips.isRecording else { return false }
        directions.close()
        tab = .map
        showParking()
        return true
    }

    func startEditing() {
        draft = selected
    }

    /// Lưu bản đang sửa. Chạm ra ngoài thẻ cũng tính là xong, để không mất chữ đã gõ.
    func finishEditing() {
        guard var station = draft else { return }
        draft = nil
        station.name = station.name.trimmingCharacters(in: .whitespacesAndNewlines)
        station.note = station.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if station.name.isEmpty { station.name = book.station(station.id)?.name ?? "Trạm mới" }
        change { $0.update(station) }
    }

    func addStation(at coordinate: CLLocationCoordinate2D) {
        let station = Station(name: "Trạm mới", latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard change({ $0.add(station) }) else { return }
        select(station.id)
        startEditing()
        toast = Toast(text: "Đã lưu")
    }

    func removeSelected() {
        guard let id = selectedID else { return }
        draft = nil
        var removal: StationBook.Removal?
        guard change({ removal = $0.remove(id) }), let removal else { return }
        selectedID = nil
        toast = Toast(text: "Đã xóa trạm", actionTitle: "Hoàn tác") { [weak self] in
            guard let self, self.change({ $0.undo(removal) }) else { return }
            self.select(id)
        }
    }

    /// Ghi xuống máy trước rồi mới đổi trên màn hình, để màn hình không khoe thứ chưa lưu được.
    @discardableResult
    private func change(_ edit: (inout StationBook) -> Void) -> Bool {
        guard loadProblem == nil else {
            toast = Toast(text: "Chưa lưu được, xem lỗi trong Cài đặt")
            return false
        }
        var next = book
        edit(&next)
        guard next != book else { return true }
        return save(next)
    }

    private func save(_ next: StationBook) -> Bool {
        do {
            try storage.save(next)
            book = next
            return true
        } catch {
            toast = Toast(text: "Chưa lưu được: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: Chỉ đường

    func startDirections() {
        if let station = selected {
            directions.begin(
                to: .init(title: station.title, point: station.point, stationID: station.id),
                stations: book.stations)
        } else if let place {
            directions.begin(to: .init(title: place.title, point: place.point, stationID: nil), stations: book.stations)
        } else if let parking = openParking {
            directions.begin(to: .init(title: "Chỗ xe đỗ", point: parking.point, stationID: nil), onFoot: true)
        }
    }

    // MARK: Sao lưu

    /// Có ảnh của các chuyến nên file có thể nặng, không làm trên luồng vẽ màn hình.
    func backupData() async throws -> Data {
        let book = book, finished = trips.trips, files = trips.storage
        return try await Task.detached {
            try Backup.encode(book, trips: files.backup(finished), at: .now)
        }.value
    }

    func readBackup(_ url: URL) async throws -> Backup {
        try await Task.detached { () throws -> Backup in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return try Backup.decode(Data(contentsOf: url))
        }.value
    }

    /// Thay toàn bộ trạm bằng trạm trong file, giữ lại bản đang có để hoàn tác.
    /// Chuyến đi thì chỉ thêm chuyến chưa có, không đụng tới chuyến trên máy.
    func replaceAll(with backup: Backup) {
        let imported = backup.stations
        do {
            if loadProblem == nil { try storage.keepBeforeImport(book) }
        } catch {
            toast = Toast(text: "Chưa nhập: \(error.localizedDescription)")
            return
        }
        var next = imported
        next.merge(builtIn: Self.builtInStations())
        draft = nil
        selectedID = nil
        guard save(next) else { return }
        let hadProblem = loadProblem != nil
        loadProblem = nil
        canUndoImport = storage.bookBeforeImport() != nil
        var text = "Đã nhập \(next.stations.count) trạm"
        do {
            let count = try trips.add(trips.newOnes(in: backup.trips))
            if count > 0 { text += ", \(count) chuyến" }
        } catch {
            text += ", chưa nhập được chuyến đi"
        }
        toast = hadProblem
            ? Toast(text: text)
            : Toast(text: text, actionTitle: "Hoàn tác") { [weak self] in
                self?.undoImport()
            }
    }

    func undoImport() {
        guard let before = storage.bookBeforeImport() else { return }
        draft = nil
        selectedID = nil
        guard save(before) else { return }
        storage.forgetBeforeImport()
        canUndoImport = false
        toast = Toast(text: "Đã lấy lại \(before.stations.count) trạm")
    }
}
