import Foundation

/// Một chuyến đi. Đường đi từng điểm nằm ở file riêng, vì dài hơn nhiều.
struct Trip: Codable, Identifiable, Equatable, Sendable {
    let id: String
    /// Để trống thì hiện tên theo buổi.
    var name = ""
    var note = ""
    let start: Date
    /// nil là đang ghi.
    var end: Date?
    var kilometers = 0.0
    /// Giờ xe lăn bánh, không tính lúc dừng.
    var hours = 0.0
    var topSpeed = 0.0
    /// Phần trăm pin lúc đi và lúc tới. Trước khi nối được xe thì là số nhập tay và số ước tính.
    var startPercent: Int?
    var endPercent: Int?
    /// Đồng hồ km của xe, có từ lúc nối được xe.
    var startOdometer: Double?
    var endOdometer: Double?
    /// Tên các file ảnh.
    var photos: [String] = []
    /// Đường đi đã bỏ bớt điểm, để vẽ hình nhỏ trong danh sách.
    var outline: [GeoPoint] = []

    init(id: String = UUID().uuidString, start: Date) {
        self.id = id
        self.start = start
    }

    var averageSpeed: Double { hours > 0 ? kilometers / hours : 0 }

    enum CodingKeys: String, CodingKey {
        case id
        case name = "ten"
        case note = "ghi_chu"
        case start = "bat_dau"
        case end = "ket_thuc"
        case kilometers = "km"
        case hours = "gio_chay"
        case topSpeed = "nhanh_nhat"
        case startPercent = "pin_dau"
        case endPercent = "pin_cuoi"
        case startOdometer = "odo_dau"
        case endOdometer = "odo_cuoi"
        case photos = "anh"
        case outline = "hinh"
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        note = try values.decodeIfPresent(String.self, forKey: .note) ?? ""
        start = try values.decode(Date.self, forKey: .start)
        end = try values.decodeIfPresent(Date.self, forKey: .end)
        kilometers = try values.decodeIfPresent(Double.self, forKey: .kilometers) ?? 0
        hours = try values.decodeIfPresent(Double.self, forKey: .hours) ?? 0
        topSpeed = try values.decodeIfPresent(Double.self, forKey: .topSpeed) ?? 0
        startPercent = try values.decodeIfPresent(Int.self, forKey: .startPercent)
        endPercent = try values.decodeIfPresent(Int.self, forKey: .endPercent)
        startOdometer = try values.decodeIfPresent(Double.self, forKey: .startOdometer)
        endOdometer = try values.decodeIfPresent(Double.self, forKey: .endOdometer)
        photos = try values.decodeIfPresent([String].self, forKey: .photos) ?? []
        let flat = try values.decodeIfPresent([Double].self, forKey: .outline) ?? []
        outline = stride(from: 0, to: flat.count - 1, by: 2).map { GeoPoint(latitude: flat[$0], longitude: flat[$0 + 1]) }
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(note, forKey: .note)
        try values.encode(start, forKey: .start)
        try values.encodeIfPresent(end, forKey: .end)
        try values.encode(kilometers, forKey: .kilometers)
        try values.encode(hours, forKey: .hours)
        try values.encode(topSpeed, forKey: .topSpeed)
        try values.encodeIfPresent(startPercent, forKey: .startPercent)
        try values.encodeIfPresent(endPercent, forKey: .endPercent)
        try values.encodeIfPresent(startOdometer, forKey: .startOdometer)
        try values.encodeIfPresent(endOdometer, forKey: .endOdometer)
        try values.encode(photos, forKey: .photos)
        try values.encode(outline.flatMap { [$0.latitude, $0.longitude] }, forKey: .outline)
    }
}

/// Một điểm trên đường đã đi.
struct TrackPoint: Equatable, Sendable {
    /// Giây tính từ lúc bắt đầu chuyến.
    var seconds: Double
    var point: GeoPoint
    var speed: Double

    /// Một dòng trong file đường đi: giây, vĩ độ, kinh độ, km/h.
    var line: String {
        String(format: "%.0f,%.6f,%.6f,%.1f\n", seconds, point.latitude, point.longitude, speed)
    }

    init(seconds: Double, point: GeoPoint, speed: Double) {
        self.seconds = seconds
        self.point = point
        self.speed = speed
    }

    /// Dòng cuối có thể bị cắt ngang khi máy tắt giữa chừng. Dòng nào đọc không được thì bỏ.
    init?(line: some StringProtocol) {
        let parts = line.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) }
        guard parts.count == 4, let seconds = parts[0], let latitude = parts[1], let longitude = parts[2],
              let speed = parts[3], abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        self.init(seconds: seconds, point: GeoPoint(latitude: latitude, longitude: longitude), speed: speed)
    }

    static func read(_ text: String) -> [TrackPoint] {
        text.split(separator: "\n").compactMap { TrackPoint(line: $0) }
    }

    /// Bỏ bớt điểm mà hình dáng đường vẫn vậy: chia đều theo km.
    static func outline(of points: [GeoPoint], limit: Int = 80) -> [GeoPoint] {
        guard points.count > limit, let first = points.first, let last = points.last else { return points }
        let total = zip(points, points.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        let gap = total / Double(limit - 1)
        var kept = [first], walked = 0.0
        for (a, b) in zip(points, points.dropFirst()) {
            walked += a.distance(to: b)
            if walked >= gap * Double(kept.count), kept.count < limit - 1 { kept.append(b) }
        }
        return kept + [last]
    }
}

/// Đang ghi một chuyến: nhận từng lần GPS báo, trả lại điểm nào đáng lưu xuống máy.
struct TripRecorder: Equatable, Sendable {
    private(set) var trip: Trip
    private(set) var meter = RideMeter()
    private(set) var hasSignal = false
    private var lastSaved: TrackPoint?

    /// Hai điểm lưu cách nhau ít nhất chừng này km. Dày hơn thì file phình mà nhìn không khác.
    private static let spacing = 0.01

    init(trip: Trip) {
        self.trip = trip
    }

    mutating func add(_ fix: Fix) -> TrackPoint? {
        guard fix.time >= trip.start, RideMeter.isUsable(fix) else { return nil }
        let isFirst = !hasSignal
        hasSignal = true
        let step = meter.add(fix)
        guard isFirst || step != nil else { return nil }
        let point = TrackPoint(
            seconds: fix.time.timeIntervalSince(trip.start), point: fix.point, speed: isFirst ? 0 : meter.speed)
        if let lastSaved, lastSaved.point.distance(to: fix.point) < Self.spacing { return nil }
        lastSaved = point
        return point
    }

    mutating func setStartPercent(_ percent: Int) {
        trip.startPercent = percent
    }

    func finished(at end: Date, percent: Int?, track: [TrackPoint]) -> Trip {
        var trip = trip
        trip.end = max(end, trip.start)
        trip.kilometers = meter.kilometers
        trip.hours = meter.hours
        // Mất sóng nhiều thì số nhanh nhất đo được có thể thấp hơn trung bình, nhìn vô lý.
        trip.topSpeed = max(meter.topSpeed, meter.averageSpeed)
        trip.endPercent = percent
        trip.outline = TrackPoint.outline(of: track.map(\.point))
        return trip
    }

    /// App bị tắt giữa chừng: tính lại chuyến từ các điểm đã lưu, tới điểm cuối cùng.
    static func recovered(_ trip: Trip, track: [TrackPoint]) -> Trip {
        var recorder = TripRecorder(trip: trip)
        for point in track {
            _ = recorder.add(Fix(
                time: trip.start.addingTimeInterval(point.seconds), point: point.point, accuracy: 5, speed: point.speed))
        }
        let end = trip.start.addingTimeInterval(track.last?.seconds ?? 0)
        return recorder.finished(at: end, percent: nil, track: track)
    }
}
