import Foundation

/// Xe demo: số bịa, để xem giao diện lúc chưa nối được xe thật. Nối được rồi thì bỏ file này.
/// Các số lấy từ app mẫu trong docs/mau_giao_dien.html.
enum DemoBike {
    static let firmware = "1.15"

    static let reading = BikeReading(
        percent: 78, motorTemperature: 41, batteryTemperature: 33, odometer: 12_480,
        cells: [31, 33, 30, 34, 32, 31, 35, 33, 38, 32, 30, 31, 33, 34, 32, 24, 31, 33, 32, 34, 30, 32, 33].map { 3300 + $0 })

    /// Pin lúc xem thử cảnh đang sạc.
    static let chargingPercent = 32
    static let health = BatteryHealth(capacity: 99, cycles: 62)

    /// Lần cuối còn thấy xe, dùng lúc xe ở xa.
    static let lastSeen = "18:20"

    // MARK: Lịch sử pin

    /// Phần trăm cuối ngày và số km, 30 ngày gần nhất, cũ nhất trước.
    private static let month: [(percent: Int, kilometers: Int)] = [
        (64, 22), (88, 14), (79, 19), (66, 26), (90, 31), (81, 17), (73, 16), (58, 30), (86, 12), (76, 21),
        (61, 29), (92, 24), (83, 18), (45, 76), (89, 85), (80, 17), (70, 20), (57, 27), (91, 13), (82, 18),
        (71, 22), (60, 23), (87, 16), (62, 42), (88, 18), (81, 25), (54, 63), (90, 31), (84, 12), (78, 17),
    ]
    /// Trung bình từng tháng, 6 tháng gần nhất.
    private static let months: [(percent: Int, kilometers: Int)] = [
        (71, 640), (68, 1180), (74, 520), (70, 905), (73, 760), (75, 812),
    ]

    static func history(
        _ period: HistoryPeriod, today: Date = .now, calendar: Calendar = .current
    ) -> BatteryHistory {
        func days(_ rows: some Collection<(percent: Int, kilometers: Int)>, by unit: Calendar.Component) -> [BatteryDay] {
            rows.enumerated().map { index, row in
                BatteryDay(
                    date: calendar.date(byAdding: unit, value: index - rows.count + 1, to: today) ?? today,
                    percent: row.percent, kilometers: row.kilometers)
            }
        }
        return switch period {
        case .week: BatteryHistory(days: days(month.suffix(7), by: .day), charges: 4, usualPlace: "Nhà")
        case .month: BatteryHistory(days: days(month, by: .day), charges: 15, usualPlace: "Nhà")
        case .all: BatteryHistory(days: days(months, by: .month), charges: 96, usualPlace: "Nhà")
        }
    }

    // MARK: Chuyến mẫu

    /// Một chuyến có đủ số của xe, để xem phần đồng hồ xe trong chi tiết chuyến.
    static let trip: Trip = {
        // Đặt theo giờ của máy để màn hình luôn hiện 07:05.
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 7, minute: 5)) ?? .now
        var trip = Trip(id: "chuyen-mau", start: start)
        trip.name = "Cuối tuần Vũng Tàu"
        trip.end = start.addingTimeInterval(135 * 60)
        trip.kilometers = 85
        trip.hours = 122.0 / 60
        trip.topSpeed = 69
        trip.startPercent = 95
        trip.endPercent = 61
        trip.startOdometer = 12_210
        trip.endOdometer = 12_296
        trip.outline = RouteReply.decodeShape(shape)
        return trip
    }()

    /// Từ chợ Bến Thành tới cửa hàng Dat Bike Vũng Tàu, đường của máy chủ Valhalla, đã bỏ bớt điểm.
    private static let shape =
        #"_`npSggjojE`sBziGh`KgdFtvDe`DzuA|qBfbHmtEhmJm[fn\||ClkXiqAdjE_uAfpg@{}[plu@uoLlf`As_Tt~`@osF~zJgd@`u"#
        + #"_@g}EpcRfZ~{D~n@jhBjlA`}AaoElaKcrJb~PgbK`kEqrEry@qyBeiA_kEjg@u{Fh{CocFzeHaqEdfBsrJgtBioMgBc}HzfAqdHg"#
        + #"}Oc{x@fyRqhIz{Nd~CziBeNzkZuzb@~yPo~IdtNycM|oh@uxQfw^q}RthXyvLtmLmm@psG`vBh~Ujd@vbn@a|O`iQytFnjIsmRo`"#
        + #"Fy~ByeBk`DoHkvOebDgbZo}Lc{p@grBdcBydCxN{_Gf~CgaJsqKnlBerOduKogo@doF}zU~rGa_SveGsoMu^uiDtwJ}xU`rBw_M|"#
        + #"dQq`XhzCe[`q@{}A|mFgeC`iE_aAxbC}hB|_AwhCjcDk_@~|Bk`D|d@_tCdoObjAbvKwnO"#
}
