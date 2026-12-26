import Foundation

enum StationKind: String, Codable, CaseIterable, Sendable {
    case hotel = "khach_san"
    case drink = "quan_nuoc"
    case food = "quan_an"
    case other = "khac"

    /// Loại lạ (file từ bản app khác) thì coi là "Khác" để không hỏng cả danh sách.
    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = StationKind(rawValue: raw) ?? .other
    }

    var label: String {
        switch self {
        case .hotel: "Khách sạn"
        case .drink: "Quán nước"
        case .food: "Quán ăn"
        case .other: "Khác"
        }
    }
}

struct Station: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var kind: StationKind
    var latitude: Double
    var longitude: Double
    var note: String
    var address: String
    /// Trạm nằm trong danh sách có sẵn của app, không phải tự lưu.
    var isBuiltIn: Bool
    /// Đã sửa trên máy, app không được tự cập nhật nữa.
    var isEdited: Bool

    init(
        id: String = UUID().uuidString,
        name: String,
        kind: StationKind = .other,
        latitude: Double,
        longitude: Double,
        note: String = "",
        address: String = "",
        isBuiltIn: Bool = false,
        isEdited: Bool = false
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.latitude = latitude
        self.longitude = longitude
        self.note = note
        self.address = address
        self.isBuiltIn = isBuiltIn
        self.isEdited = isEdited
    }

    /// Cùng tên khóa với docs/tram_sac.json.
    enum CodingKeys: String, CodingKey {
        case id
        case name = "ten"
        case kind = "loai"
        case latitude = "lat"
        case longitude = "lng"
        case note = "ghi_chu"
        case address = "dia_chi"
        case isBuiltIn = "co_san"
        case isEdited = "da_sua"
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        kind = try values.decodeIfPresent(StationKind.self, forKey: .kind) ?? .other
        latitude = try values.decode(Double.self, forKey: .latitude)
        longitude = try values.decode(Double.self, forKey: .longitude)
        note = try values.decodeIfPresent(String.self, forKey: .note) ?? ""
        address = try values.decodeIfPresent(String.self, forKey: .address) ?? ""
        isBuiltIn = try values.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        isEdited = try values.decodeIfPresent(Bool.self, forKey: .isEdited) ?? false
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            throw DecodingError.dataCorruptedError(
                forKey: .latitude, in: values, debugDescription: "Tọa độ không hợp lệ")
        }
    }

    /// Ghi chú hiện trước tên, vì tên trên Google Maps hay là chỗ gần đó.
    /// Khách sạn thì ngược lại, vì ghi chú thường chỉ là giá phòng.
    var title: String {
        kind == .hotel || note.isEmpty ? name : note
    }

    var subtitle: String {
        let extra = kind == .hotel ? note : (note.isEmpty ? "" : name)
        return [kind.label, extra, address].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func matches(_ query: String) -> Bool {
        let needle = Self.plain(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return !needle.isEmpty && Self.plain("\(name) \(note) \(address)").contains(needle)
    }

    /// Bỏ dấu và chữ hoa để gõ không dấu vẫn tìm ra.
    private static func plain(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
    }
}
