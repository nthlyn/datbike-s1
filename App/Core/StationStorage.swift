import Foundation

enum StorageError: LocalizedError {
    case newerVersion
    case unreadable
    case notABackup

    var errorDescription: String? {
        switch self {
        case .newerVersion: "File này từ bản app mới hơn, bản đang cài không đọc được."
        case .unreadable: "File trạm trên máy bị hỏng."
        case .notABackup: "File này không phải bản sao lưu của app."
        }
    }
}

/// Đọc và ghi file trạm. Chuyến đi và pin dùng file riêng, không đụng file này.
struct StationStorage: Sendable {
    let directory: URL

    enum Loaded {
        case firstLaunch
        case book(StationBook)
        /// File chính hỏng, lấy lại được từ bản lưu ngay trước đó.
        case recovered(StationBook)
    }

    private var current: URL { directory.appendingPathComponent("tram.json") }
    private var previous: URL { directory.appendingPathComponent("tram.truoc.json") }
    private var broken: URL { directory.appendingPathComponent("tram.hong.json") }
    private var beforeImport: URL { directory.appendingPathComponent("tram.truoc-khi-nhap.json") }

    func load() throws -> Loaded {
        let files = FileManager.default
        guard files.fileExists(atPath: current.path) || files.fileExists(atPath: previous.path) else {
            return .firstLaunch
        }
        do {
            return .book(try read(current))
        } catch StorageError.newerVersion {
            throw StorageError.newerVersion
        } catch {
            guard let book = try? read(previous) else { throw StorageError.unreadable }
            return .recovered(book)
        }
    }

    func save(_ book: StationBook) throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        if let old = try? Data(contentsOf: current) {
            // File cũ còn đọc được thì giữ làm bản dự phòng, hỏng thì để riêng ra chứ không xóa.
            let readable = (try? JSONDecoder().decode(StationBook.self, from: old)) != nil
            try old.write(to: readable ? previous : broken, options: .atomic)
        }
        try Self.encoder.encode(book).write(to: current, options: .atomic)
    }

    func keepBeforeImport(_ book: StationBook) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.encoder.encode(book).write(to: beforeImport, options: .atomic)
    }

    func bookBeforeImport() -> StationBook? {
        try? read(beforeImport)
    }

    func forgetBeforeImport() {
        try? FileManager.default.removeItem(at: beforeImport)
    }

    private func read(_ url: URL) throws -> StationBook {
        try JSONDecoder().decode(StationBook.self, from: Data(contentsOf: url))
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

/// File xuất ra. Đợt sau thêm mục mới bên cạnh `tram_sac`, bản cũ bỏ qua mục nó không biết.
struct Backup: Codable, Sendable {
    static let appID = "datbike-s1"

    var app = Backup.appID
    var exportedAt: String
    var stations: StationBook
    /// nil khi file xuất từ bản app chưa có Hành trình.
    var trips: [TripBackup]?

    enum CodingKeys: String, CodingKey {
        case app = "ung_dung"
        case exportedAt = "xuat_luc"
        case stations = "tram_sac"
        case trips = "chuyen_di"
    }

    static func encode(_ book: StationBook, trips: [TripBackup], at date: Date) throws -> Data {
        let backup = Backup(exportedAt: ISO8601DateFormatter().string(from: date), stations: book, trips: trips)
        return try TripStorage.encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> Backup {
        do {
            let backup = try TripStorage.decoder.decode(Backup.self, from: data)
            guard backup.app == appID else { throw StorageError.notABackup }
            return backup
        } catch StorageError.newerVersion {
            throw StorageError.newerVersion
        } catch {
            throw StorageError.notABackup
        }
    }
}
