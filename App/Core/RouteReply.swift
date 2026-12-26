import Foundation

/// Nói chuyện với máy chủ tìm đường Valhalla.
/// https://github.com/valhalla/valhalla/blob/master/docs/docs/api/route/api-reference.md
enum RouteReply {
    enum Problem: Error, Equatable {
        case noRoad
        case tooFar
        case busy
        case offline
        case server
    }

    /// Đi bằng gì để hỏi đường. Xe máy bị cấm vào cao tốc, mà dữ liệu bản đồ có chỗ chưa ghi điều đó.
    enum Vehicle: CaseIterable {
        /// Đường hợp lý nhất, nhưng có lúc vào cao tốc (thử Hà Nội đi Hải Phòng).
        case motorcycle
        /// Không bao giờ vào cao tốc, nhưng máy chủ chỉ nhận dưới 200 km và hay đi vòng.
        case scooter
        /// Tránh cao tốc cho đường dài, đi vòng nhiều nhất.
        case motorcycleAvoidingMotorways
        /// Đi bộ ra chỗ đỗ xe.
        case onFoot
    }

    /// `heading`: đang chạy về hướng nào, để đường mới không bắt đầu ngược chiều xe đang chạy.
    static func request(through points: [GeoPoint], by vehicle: Vehicle, heading: Double? = nil) throws -> Data {
        struct Location: Encodable { let lat, lon: Double; let heading: Int? }
        struct Options: Encodable { var top_speed: Int?; var use_highways: Double? }
        struct Body: Encodable {
            let locations: [Location]
            let costing: String
            let costing_options: [String: Options]
            let directions_type = "maneuvers"
        }
        let costing = switch vehicle {
        case .onFoot: "pedestrian"
        case .scooter: "motor_scooter"
        case .motorcycle, .motorcycleAvoidingMotorways: "motorcycle"
        }
        let options = switch vehicle {
        case .motorcycle, .onFoot: Options()
        case .scooter: Options(top_speed: 80)
        case .motorcycleAvoidingMotorways: Options(use_highways: 0)
        }
        return try JSONEncoder().encode(Body(
            locations: points.enumerated().map { index, point in
                Location(
                    lat: point.latitude, lon: point.longitude,
                    heading: index == 0 ? heading.map { Int($0.rounded()) % 360 } : nil)
            },
            costing: costing, costing_options: [costing: options]))
    }

    static func decode(_ data: Data, status: Int) throws -> Route {
        guard status == 200 else {
            struct Failure: Decodable { let error_code: Int? }
            let code = (try? JSONDecoder().decode(Failure.self, from: data))?.error_code
            switch (status, code) {
            case (429, _): throw Problem.busy
            case (_, 154): throw Problem.tooFar
            case (_, 171), (_, 442): throw Problem.noRoad
            default: throw Problem.server
            }
        }
        struct Reply: Decodable {
            struct Trip: Decodable { let legs: [Leg]; let summary: Flags }
            struct Flags: Decodable { let has_highway: Bool?; let has_ferry: Bool? }
            struct Leg: Decodable { let shape: String; let summary: Summary; let maneuvers: [Turn.Maneuver]? }
            struct Summary: Decodable { let length: Double; let time: Double }
            let trip: Trip
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw Problem.server }
        var points: [GeoPoint] = []
        var turns: [Turn] = []
        for (index, leg) in reply.trip.legs.enumerated() {
            let shape = decodeShape(leg.shape)
            let isJoined = !points.isEmpty && points.last == shape.first
            turns += Turn.list(from: leg.maneuvers ?? [], offset: points.count - (isJoined ? 1 : 0), stop: index)
            points += isJoined ? shape.dropFirst() : shape[...]
        }
        guard points.count > 1 else { throw Problem.noRoad }
        return Route(
            points: points,
            legs: reply.trip.legs.map { Route.Leg(kilometers: $0.summary.length, hours: $0.summary.time / 3600) },
            usesMotorway: reply.trip.summary.has_highway ?? false,
            usesFerry: reply.trip.summary.has_ferry ?? false,
            turns: turns)
    }

    /// Đường nén dạng polyline, 6 số lẻ.
    /// https://developers.google.com/maps/documentation/utilities/polylinealgorithm
    static func decodeShape(_ text: String) -> [GeoPoint] {
        var points: [GeoPoint] = []
        var bytes = text.utf8.makeIterator()
        func next() -> Int? {
            var value = 0, shift = 0
            while let byte = bytes.next() {
                let chunk = Int(byte) - 63
                guard chunk >= 0, shift < 60 else { return nil }
                value |= (chunk & 0x1f) << shift
                shift += 5
                if chunk < 0x20 { return value & 1 == 1 ? ~(value >> 1) : value >> 1 }
            }
            return nil
        }
        var latitude = 0, longitude = 0
        while let dLat = next(), let dLng = next() {
            latitude += dLat
            longitude += dLng
            points.append(GeoPoint(latitude: Double(latitude) / 1e6, longitude: Double(longitude) / 1e6))
        }
        return points
    }
}
