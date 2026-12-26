import Foundation

/// File của các chuyến đi. Mỗi chuyến có một file thông tin, một file đường đi ghi nối dần, và các file ảnh.
struct TripStorage: Sendable {
    let directory: URL

    struct Loaded {
        /// Mới nhất trước.
        var trips: [Trip] = []
        /// Chuyến đang ghi thì app bị tắt, đã chốt ở điểm cuối cùng.
        var recovered: [Trip.ID] = []
        var unreadable = 0
    }

    private var trash: URL { directory.appendingPathComponent("da-xoa", isDirectory: true) }

    func load() -> Loaded {
        let files = FileManager.default
        try? files.removeItem(at: trash)
        var loaded = Loaded()
        let names = (try? files.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasSuffix(".json") {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)),
                  var trip = try? Self.decoder.decode(Trip.self, from: data), "\(trip.id).json" == name
            else {
                loaded.unreadable += 1
                continue
            }
            if trip.end == nil {
                trip = TripRecorder.recovered(trip, track: track(of: trip.id))
                // Chưa đi được bao xa thì không đáng giữ.
                guard trip.kilometers >= Self.shortest else {
                    remove(trip.id)
                    continue
                }
                try? save(trip)
                loaded.recovered.append(trip.id)
            }
            loaded.trips.append(trip)
        }
        loaded.trips.sort { $0.start > $1.start }
        return loaded
    }

    /// Dưới chừng này km thì coi như bấm nhầm.
    static let shortest = 0.05

    func save(_ trip: Trip) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.encoder.encode(trip).write(to: info(trip.id), options: .atomic)
    }

    // MARK: Đường đi

    func append(_ point: TrackPoint, to id: Trip.ID) throws {
        let data = Data(point.line.utf8)
        guard let file = try? FileHandle(forWritingTo: trackFile(id)) else {
            return try data.write(to: trackFile(id))
        }
        defer { try? file.close() }
        try file.seekToEnd()
        try file.write(contentsOf: data)
    }

    func track(of id: Trip.ID) -> [TrackPoint] {
        guard let data = try? Data(contentsOf: trackFile(id)) else { return [] }
        return TrackPoint.read(String(decoding: data, as: UTF8.self))
    }

    // MARK: Ảnh

    func addPhoto(_ data: Data, to id: Trip.ID) throws -> String {
        let name = "\(id)-\(UUID().uuidString).jpg"
        try data.write(to: photo(name), options: .atomic)
        return name
    }

    func photo(_ name: String) -> URL { directory.appendingPathComponent(name) }

    func removePhoto(_ name: String) {
        try? FileManager.default.removeItem(at: photo(name))
    }

    // MARK: Xóa và hoàn tác

    /// Dời vào thùng rác. Lần mở app sau mới xóa hẳn.
    func moveToTrash(_ id: Trip.ID) throws {
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        try move(id, from: directory, to: trash)
    }

    func restore(_ id: Trip.ID) throws {
        try move(id, from: trash, to: directory)
    }

    func remove(_ id: Trip.ID) {
        for name in names(of: id, in: directory) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    private func move(_ id: Trip.ID, from old: URL, to new: URL) throws {
        // File thông tin dời sau cùng: đứt giữa chừng thì chuyến vẫn còn trong danh sách.
        for name in names(of: id, in: old).sorted(by: { !$0.hasSuffix(".json") && $1.hasSuffix(".json") }) {
            let target = new.appendingPathComponent(name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: old.appendingPathComponent(name), to: target)
        }
    }

    private func names(of id: Trip.ID, in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix(id) }
    }

    private func info(_ id: Trip.ID) -> URL { directory.appendingPathComponent("\(id).json") }
    private func trackFile(_ id: Trip.ID) -> URL { directory.appendingPathComponent("\(id).duong") }

    // MARK: Sao lưu

    func backup(_ trips: [Trip]) -> [TripBackup] {
        trips.map { trip in
            var photos: [String: Data] = [:]
            for name in trip.photos { photos[name] = try? Data(contentsOf: photo(name)) }
            let track = (try? Data(contentsOf: trackFile(trip.id))).map { String(decoding: $0, as: UTF8.self) }
            return TripBackup(trip: trip, track: track ?? "", photos: photos)
        }
    }

    /// Thêm các chuyến chưa có trên máy, trả lại các chuyến đã thêm. Chuyến đang có thì giữ nguyên bản trên máy.
    func add(_ backups: [TripBackup], except existing: Set<Trip.ID>) throws -> [Trip] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var added: [Trip] = []
        for backup in backups where !existing.contains(backup.trip.id) && backup.trip.end != nil {
            // Mã chuyến thành tên file, nên không nhận mã lạ có dấu gạch chéo.
            guard UUID(uuidString: backup.trip.id) != nil else { continue }
            var trip = backup.trip
            trip.photos = trip.photos.filter { $0.hasPrefix(trip.id) && !$0.contains("/") && backup.photos[$0] != nil }
            for name in trip.photos { try backup.photos[name]?.write(to: photo(name), options: .atomic) }
            try Data(backup.track.utf8).write(to: trackFile(trip.id), options: .atomic)
            try save(trip)
            added.append(trip)
        }
        return added
    }

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Một chuyến trong file sao lưu, kèm đường đi và ảnh.
struct TripBackup: Codable, Sendable {
    var trip: Trip
    var track: String
    var photos: [String: Data]

    enum CodingKeys: String, CodingKey {
        case trip = "chuyen"
        case track = "duong"
        case photos = "anh"
    }
}
