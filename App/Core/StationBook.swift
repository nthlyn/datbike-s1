import Foundation

/// Toàn bộ trạm trên máy, kèm danh sách trạm có sẵn đã bị xóa.
struct StationBook: Codable, Equatable, Sendable {
    /// Tăng số này khi đổi cấu trúc file. Bản app cũ gặp số lớn hơn thì không đọc và không ghi đè.
    static let currentVersion = 1

    private(set) var version = StationBook.currentVersion
    private(set) var stations: [Station] = []
    /// Trạm có sẵn mà Lyn đã xóa, để bản app sau không thêm lại.
    private(set) var removedBuiltInIDs: Set<Station.ID> = []

    init(builtIn: [Station] = []) {
        merge(builtIn: builtIn)
    }

    enum CodingKeys: String, CodingKey {
        case version = "phien_ban"
        case stations = "tram"
        case removedBuiltInIDs = "da_xoa"
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let fileVersion = try values.decode(Int.self, forKey: .version)
        guard fileVersion <= Self.currentVersion else { throw StorageError.newerVersion }
        stations = try values.decode([Station].self, forKey: .stations)
        removedBuiltInIDs = try values.decodeIfPresent(Set<Station.ID>.self, forKey: .removedBuiltInIDs) ?? []
        guard Set(stations.map(\.id)).count == stations.count else {
            throw DecodingError.dataCorruptedError(
                forKey: .stations, in: values, debugDescription: "Có hai trạm trùng mã")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(version, forKey: .version)
        try values.encode(stations, forKey: .stations)
        try values.encode(removedBuiltInIDs.sorted(), forKey: .removedBuiltInIDs)
    }

    func station(_ id: Station.ID?) -> Station? {
        stations.first { $0.id == id }
    }

    /// Đưa danh sách có sẵn của bản app này vào: thêm trạm mới, cập nhật trạm chưa đụng.
    /// Trạm đã sửa giữ nguyên, trạm đã xóa không quay lại, trạm bị rút khỏi danh sách vẫn còn.
    mutating func merge(builtIn: [Station]) {
        for var fresh in builtIn where !removedBuiltInIDs.contains(fresh.id) {
            fresh.isBuiltIn = true
            fresh.isEdited = false
            if let index = stations.firstIndex(where: { $0.id == fresh.id }) {
                if !stations[index].isEdited { stations[index] = fresh }
            } else {
                stations.append(fresh)
            }
        }
    }

    mutating func add(_ station: Station) {
        stations.append(station)
    }

    /// Lưu nội dung đã sửa. Không đổi gì thì trạm vẫn tính là chưa đụng.
    mutating func update(_ station: Station) {
        guard let index = stations.firstIndex(where: { $0.id == station.id }),
              stations[index] != station else { return }
        stations[index] = station
        stations[index].isEdited = true
    }

    struct Removal: Sendable {
        let station: Station
        let index: Int
    }

    mutating func remove(_ id: Station.ID) -> Removal? {
        guard let index = stations.firstIndex(where: { $0.id == id }) else { return nil }
        let station = stations.remove(at: index)
        if station.isBuiltIn { removedBuiltInIDs.insert(id) }
        return Removal(station: station, index: index)
    }

    mutating func undo(_ removal: Removal) {
        guard station(removal.station.id) == nil else { return }
        stations.insert(removal.station, at: min(removal.index, stations.count))
        removedBuiltInIDs.remove(removal.station.id)
    }
}
