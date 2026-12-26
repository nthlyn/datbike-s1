import Foundation

/// Một địa chỉ tìm được, chưa phải trạm đã lưu.
struct Place: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let point: GeoPoint
}

/// Nói chuyện với máy chủ tìm địa chỉ Nominatim.
enum PlaceReply {
    /// Bản đồ đã theo đơn vị hành chính mới, không còn "Quận 1", nên gõ kèm quận số thì ra sai hoặc không ra gì.
    /// Quận đánh số chỉ TP.HCM từng có, nên đổi thành tên thành phố.
    static func query(from text: String) -> String {
        let district = #/(?i),?\s*\b(quận|quan|q)[.\s]*\d{1,2}\b/#
        guard text.contains(district) else { return text }
        let rest = text.replacing(district, with: "")
        let hasCity = rest.contains(#/(?i)hồ chí minh|ho chi minh|hcm|sài gòn|sai gon/#)
        return hasCity ? rest : rest + ", Thành phố Hồ Chí Minh"
    }

    /// https://nominatim.org/release-docs/latest/api/Output/
    static func decode(_ data: Data) throws -> [Place] {
        struct Item: Decodable { let place_id: Int; let display_name, lat, lon: String }
        var seen = Set<String>()
        return try JSONDecoder().decode([Item].self, from: data).compactMap { item in
            guard let latitude = Double(item.lat), let longitude = Double(item.lon) else { return nil }
            // display_name là cả chuỗi địa chỉ, kết thúc bằng mã bưu chính và "Việt Nam".
            var parts = item.display_name.components(separatedBy: ", ").filter { Int($0) == nil || $0.count != 5 }
            if parts.last == "Việt Nam" { parts.removeLast() }
            // Số nhà đứng riêng thì ghép với tên đường: "72", "Đường Lê Thánh Tôn".
            if let number = parts.firstIndex(where: { $0.first?.isNumber == true && !$0.contains(" ") }),
               number + 1 < parts.count {
                parts[number] += " " + parts.remove(at: number + 1)
            }
            guard let title = parts.first, seen.insert(parts.joined(separator: ", ")).inserted else { return nil }
            return Place(
                id: String(item.place_id), title: title, subtitle: parts.dropFirst().joined(separator: ", "),
                point: GeoPoint(latitude: latitude, longitude: longitude))
        }
    }
}
