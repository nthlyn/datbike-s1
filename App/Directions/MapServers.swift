import Foundation

/// Hai máy chủ miễn phí app hỏi khi cần: tìm đường và tìm địa chỉ.
/// Cả hai xin đừng gọi dồn dập, nên app chỉ gọi khi người dùng bấm.
enum MapServers {
    /// Máy chủ của FOSSGIS: https://github.com/valhalla/valhalla#demo-server
    static func route(through points: [GeoPoint], onFoot: Bool = false, heading: Double? = nil) async throws -> Route {
        if onFoot { return try await route(through: points, by: .onFoot, heading: nil) }
        let best = try await route(through: points, by: .motorcycle, heading: heading)
        guard best.usesMotorway else { return best }
        do {
            return try await route(through: points, by: .scooter, heading: heading)
        } catch RouteReply.Problem.tooFar {
            return try await route(through: points, by: .motorcycleAvoidingMotorways, heading: heading)
        }
    }

    private static func route(
        through points: [GeoPoint], by vehicle: RouteReply.Vehicle, heading: Double?
    ) async throws -> Route {
        var request = request(URL(string: "https://valhalla1.openstreetmap.de/route")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try RouteReply.request(through: points, by: vehicle, heading: heading)
        let (data, status) = try await send(request)
        return try RouteReply.decode(data, status: status)
    }

    /// Quy định dùng: https://operations.osmfoundation.org/policies/nominatim/
    /// (tối đa 1 lần mỗi giây, phải xưng tên app, cấm tìm theo từng chữ gõ).
    static func places(matching text: String, near center: GeoPoint) async throws -> [Place] {
        // Ưu tiên quanh chỗ đang xem, không loại chỗ khác.
        let box = [center.longitude - 0.5, center.latitude + 0.5, center.longitude + 0.5, center.latitude - 0.5]
        var link = URLComponents(string: "https://nominatim.openstreetmap.org/search")!
        link.queryItems = [
            URLQueryItem(name: "q", value: PlaceReply.query(from: text)),
            URLQueryItem(name: "format", value: "jsonv2"),
            URLQueryItem(name: "limit", value: "8"),
            URLQueryItem(name: "countrycodes", value: "vn"),
            URLQueryItem(name: "accept-language", value: "vi"),
            URLQueryItem(name: "viewbox", value: box.map { String(format: "%.2f", $0) }.joined(separator: ",")),
        ]
        let (data, status) = try await send(request(link.url!))
        guard status == 200 else { throw status == 429 ? RouteReply.Problem.busy : .server }
        return try PlaceReply.decode(data)
    }

    private static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 20)
        // Cả hai muốn app tự xưng tên. Tên chung chung, không có gì của chủ xe.
        request.setValue("personal-ebike-map/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("personal-ebike-map", forHTTPHeaderField: "X-Client-Id")
        return request
    }

    private static func send(_ request: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch let error as URLError where error.code != .cancelled {
            throw error.code == .timedOut ? RouteReply.Problem.server : .offline
        }
    }
}

extension RouteReply.Problem {
    var text: String {
        switch self {
        case .noRoad: "Không tìm được đường tới chỗ này"
        case .tooFar: "Xa quá, máy chủ không tìm đường được"
        case .busy: "Máy chủ đang bận, đợi một chút rồi thử lại"
        case .offline: "Không có mạng"
        case .server: "Máy chủ chưa trả lời, thử lại sau"
        }
    }
}
