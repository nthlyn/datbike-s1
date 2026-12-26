import Foundation

// Chạy thử phần lưu trạm, chuyến đi, tính đường và pin, không cần iPhone:
//   swiftc -D DEBUG -swift-version 6 App/Core/*.swift Tests/*.swift -o /tmp/thu && /tmp/thu docs/tram_sac.json

nonisolated(unsafe) var failures = 0
@MainActor func check(_ ok: Bool, _ what: String) {
    print(ok ? "  đạt   \(what)" : "  HỎNG  \(what)")
    if !ok { failures += 1 }
}

let seeds = try JSONDecoder().decode(
    [Station].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))

print("Danh sách có sẵn")
check(seeds.count == 50, "đủ 50 trạm")
check(Set(seeds.map(\.id)).count == seeds.count, "mã không trùng")
check(seeds.allSatisfy { (8...24).contains($0.latitude) && (102...110).contains($0.longitude) }, "tọa độ nằm ở Việt Nam")

print("Cập nhật danh sách có sẵn")
var book = StationBook(builtIn: seeds)
check(book.stations.count == 50 && book.stations.allSatisfy { $0.isBuiltIn && !$0.isEdited }, "lần đầu chép đủ")
var edited = seeds[0]
edited.isBuiltIn = true
edited.note = "Tao tự sửa"
book.update(edited)
let own = Station(name: "Trạm tự lưu", latitude: 10, longitude: 106)
book.add(own)
let removed = book.remove(seeds[1].id)!
var nextSeeds = seeds
nextSeeds[0].note = "bản mới"
nextSeeds[1].note = "bản mới"
nextSeeds[2].note = "bản mới"
nextSeeds.remove(at: 3)
nextSeeds.append(Station(id: "tram-054", name: "Trạm mới", latitude: 11, longitude: 107))
var updated = book
updated.merge(builtIn: nextSeeds)
check(updated.station(seeds[0].id)?.note == "Tao tự sửa", "trạm đã sửa giữ nguyên")
check(updated.station(seeds[1].id) == nil, "trạm đã xóa không quay lại")
check(updated.station(seeds[2].id)?.note == "bản mới", "trạm chưa đụng được cập nhật")
check(updated.station(seeds[3].id) != nil, "trạm bị rút khỏi danh sách vẫn còn")
check(updated.station("tram-054") != nil, "trạm mới được thêm")
check(updated.station(own.id) == own, "trạm tự lưu giữ nguyên")
var again = updated
again.merge(builtIn: nextSeeds)
check(again == updated, "mở app lần nữa không đổi gì")
var untouched = book
untouched.update(untouched.station(seeds[4].id)!)
check(untouched.station(seeds[4].id)?.isEdited == false, "bấm Sửa rồi Xong mà không đổi gì thì chưa tính là sửa")

print("Hoàn tác xóa")
var undone = book
undone.undo(removed)
check(undone.stations[1].id == seeds[1].id && undone.removedBuiltInIDs.isEmpty, "trạm về đúng chỗ cũ")
undone.undo(removed)
check(undone.stations.count { $0.id == seeds[1].id } == 1, "bấm hai lần không thành hai trạm")

print("Lưu file")
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("thu-\(UUID().uuidString)")
let storage = StationStorage(directory: folder)
let main = folder.appendingPathComponent("tram.json")
if case .firstLaunch = try storage.load() { check(true, "chưa có file thì là lần đầu") } else { check(false, "chưa có file thì là lần đầu") }
try storage.save(StationBook(builtIn: seeds))
try storage.save(book)
if case .book(let loaded) = try storage.load() { check(loaded == book, "đọc lại y như lúc lưu") } else { check(false, "đọc lại y như lúc lưu") }
try Data("hỏng".utf8).write(to: main)
if case .recovered(let loaded) = try storage.load() { check(loaded == StationBook(builtIn: seeds), "file hỏng thì lấy bản ngay trước") } else { check(false, "file hỏng thì lấy bản ngay trước") }
try storage.save(book)
if case .book(let loaded) = try storage.load() { check(loaded == book, "lưu tiếp được sau khi hỏng") } else { check(false, "lưu tiếp được sau khi hỏng") }
check(FileManager.default.fileExists(atPath: folder.appendingPathComponent("tram.hong.json").path), "file hỏng được để riêng, không xóa")
let newer = Data(#"{"phien_ban": 99, "tram": []}"#.utf8)
try newer.write(to: main)
do { _ = try storage.load(); check(false, "file của bản mới hơn bị từ chối") } catch StorageError.newerVersion { check(true, "file của bản mới hơn bị từ chối") }
try storage.keepBeforeImport(book)
check(storage.bookBeforeImport() == book, "giữ được bản trước khi nhập")
storage.forgetBeforeImport()
check(storage.bookBeforeImport() == nil, "bỏ được bản trước khi nhập")
try FileManager.default.removeItem(at: folder)

print("Xuất và nhập file")
let backup = try Backup.encode(updated, trips: [], at: Date(timeIntervalSince1970: 1_800_000_000))
check(try Backup.decode(backup).stations == updated, "nhập lại y như lúc xuất")
var laterApp = try JSONSerialization.jsonObject(with: backup) as! [String: Any]
laterApp["hanh_trinh"] = [["ten": "Xuyên Việt"]]
check(try Backup.decode(JSONSerialization.data(withJSONObject: laterApp)).stations == updated, "bỏ qua mục của đợt sau")
@MainActor func rejects(_ text: String, _ what: String) {
    do { _ = try Backup.decode(Data(text.utf8)); check(false, what) } catch { check(error is StorageError, what) }
}
rejects("[]", "từ chối file lạ")
rejects(#"{"ung_dung":"khac","xuat_luc":"","tram_sac":{"phien_ban":1,"tram":[]}}"#, "từ chối file của app khác")
rejects(#"{"ung_dung":"datbike-s1","xuat_luc":"","tram_sac":{"phien_ban":1,"tram":[{"id":"a","ten":"x","lat":200,"lng":0}]}}"#, "từ chối tọa độ sai")
rejects(#"{"ung_dung":"datbike-s1","xuat_luc":"","tram_sac":{"phien_ban":1,"tram":[{"id":"a","ten":"x","lat":1,"lng":0},{"id":"a","ten":"y","lat":1,"lng":0}]}}"#, "từ chối mã trùng")

print("Tên hiện ra và tìm trạm")
let hotel = Station(name: "Khách sạn Bảo Sơn", kind: .hotel, latitude: 0, longitude: 0, note: "350k")
let drink = Station(name: "Ghim đã thả", kind: .drink, latitude: 0, longitude: 0, note: "Quán nước mía", address: "Song Phú")
check(hotel.title == "Khách sạn Bảo Sơn" && hotel.subtitle == "Khách sạn · 350k", "khách sạn hiện tên trước")
check(drink.title == "Quán nước mía" && drink.subtitle == "Quán nước · Ghim đã thả · Song Phú", "trạm khác hiện ghi chú trước")
check(seeds.filter { $0.matches("da lat") }.count == 1, "gõ không dấu tìm ra Đà Lạt")
check(seeds.filter { $0.matches("ĐIỆN NƯỚC") }.count == 1, "gõ chữ hoa tìm ra")
check(seeds.allSatisfy { !$0.matches("  ") }, "ô trống không ra gì")

print("Gộp ghim")
for zoom in stride(from: 4.0, through: 18, by: 0.5) {
    let groups = StationGroup.make(from: seeds, zoom: zoom, selected: nil)
    if groups.flatMap(\.stations).count != 50 { check(false, "mức \(zoom) thiếu trạm") }
}
let far = StationGroup.make(from: seeds, zoom: 5, selected: nil)
let near = StationGroup.make(from: seeds, zoom: 15, selected: nil)
print("  mức 5 còn \(far.count) ghim, mức 15 còn \(near.count) ghim")
check(far.count < 30 && near.count == 50, "nhìn xa thì gộp, phóng to thì tách hết")
let picked = StationGroup.make(from: seeds, zoom: 5, selected: seeds[0].id)
check(picked.contains { $0.isSingle && $0.stations[0].id == seeds[0].id }, "trạm đang chọn đứng riêng")
check(far.allSatisfy { $0.kindCounts.reduce(0) { $0 + $1.count } == $0.stations.count }, "đếm loại trong ghim gộp đủ")

print("Đường đi")
// Đường thẳng lên phía bắc, 0,01 độ vĩ là khoảng 1,11 km.
@MainActor func north(_ degrees: Double, _ side: Double = 0) -> GeoPoint { GeoPoint(latitude: 10 + degrees, longitude: 106 + side) }
let straight = Route(points: [north(0), north(1), north(2)], legs: [.init(kilometers: 240, hours: 6)])
let middle = straight.nearest(to: north(0.5, 0.01))
check(abs(middle.along - 60) < 0.5 && abs(middle.offset - 1.09) < 0.02, "đo đúng km thứ mấy và cách đường bao xa")
check(abs(straight.hoursLeft(from: 120) - 3) < 0.01, "còn nửa đường thì còn nửa giờ chạy")
let twoLegs = Route(points: [north(0), north(1), north(2)], legs: [.init(kilometers: 120, hours: 2), .init(kilometers: 120, hours: 4)])
check(abs(twoLegs.hoursLeft(from: 60) - 5) < 0.01 && twoLegs.kilometers(toStop: 0) == 120, "tính giờ theo từng đoạn")
// Rẽ vào trạm 2 km rồi quay ra đúng đường cũ.
let spur = Route(
    points: [north(0), north(0.1), north(0.1, 0.02), north(0.1), north(0.2)], legs: [.init(kilometers: 26.6, hours: 1)])
let goingIn = spur.nearest(to: north(0.1, 0.01))
check(goingIn.along < 13.3, "đang vào trạm thì chưa nhảy sang lượt quay ra")
check(spur.nearest(to: north(0.1, 0.01), after: 13.4).along > 13.4, "đã qua trạm thì tính lượt quay ra")

print("Pin và chỗ ghé sạc")
check(Battery.verdict(distance: 100, percent: 100) == .enough(left: 100), "đủ pin")
check(Battery.verdict(distance: 190, percent: 100) == .tight(left: 10), "sát pin")
check(Battery.verdict(distance: 110, percent: 40) == .short(missing: 30), "thiếu pin")
@MainActor func stop(_ id: String, _ along: Double, _ offset: Double = 0) -> ChargePlan.Stop { .init(stationID: id, along: along, offset: offset) }
@MainActor func planned(_ distance: Double, _ percent: Int, _ stops: [ChargePlan.Stop]) -> String {
    let plan = ChargePlan.make(distance: distance, percent: percent, candidates: stops)
    return plan.stops.map(\.stationID).joined(separator: ",") + (plan.gap > 0 ? "|\(Int(plan.gap.rounded()))" : "")
}
check(planned(170, 100, [stop("a", 100)]) == "", "đủ pin thì không bắt ghé")
check(planned(260, 100, [stop("a", 50), stop("b", 100), stop("c", 200)]) == "b", "một lần dừng là đủ thì chỉ dừng một lần")
check(planned(260, 100, [stop("a", 100, 4), stop("b", 130, 0.1), stop("c", 160, 3)]) == "b", "cùng số lần dừng thì chọn trạm sát đường")
check(planned(480, 100, [stop("a", 160), stop("b", 170), stop("c", 320), stop("d", 340)]).split(separator: ",").count == 2, "đường dài thì dừng nhiều lần")
check(planned(480, 100, [stop("a", 160)]) == "a|320", "thiếu trạm đoạn cuối thì nói rõ")
check(planned(240, 20, [stop("a", 160)]) == "|240", "không trạm nào vừa tầm")
check(planned(60, 10, [stop("a", 10)]) == "a", "pin yếu vẫn gợi ý được trạm gần")
let all = ChargePlan.candidates(on: straight, stations: [
    Station(id: "gần", name: "", latitude: 10.5, longitude: 106.01),
    Station(id: "xa", name: "", latitude: 10.5, longitude: 106.2),
    Station(id: "chỗ đi", name: "", latitude: 10.001, longitude: 106),
    Station(id: "chỗ tới", name: "", latitude: 11.99, longitude: 106),
])
check(all.map(\.stationID) == ["gần"], "chỉ lấy trạm gần đường, bỏ chỗ đi và chỗ tới")

print("Đọc trả lời của máy chủ")
// Ví dụ trong https://developers.google.com/maps/documentation/utilities/polylinealgorithm, hệ số 1e6 thay cho 1e5.
let shape = RouteReply.decodeShape("_p~iF~ps|U_ulLnnqC_mqNvxq`@")
check(shape.count == 3 && abs(shape[0].latitude - 3.85) < 1e-9 && abs(shape[2].longitude + 12.6453) < 1e-9, "giải nén đường")
@MainActor func problem(_ status: Int, _ code: Int) -> RouteReply.Problem? {
    do { _ = try RouteReply.decode(Data("{\"error_code\":\(code)}".utf8), status: status); return nil } catch { return error as? RouteReply.Problem }
}
check(problem(400, 442) == .noRoad && problem(400, 154) == .tooFar && problem(429, 0) == .busy && problem(502, 0) == .server, "phân biệt các kiểu lỗi")
let trip = Data(#"{"trip":{"status":0,"summary":{"has_highway":false,"has_ferry":true},"legs":[{"shape":"_gjaR_gvdiE_ibE_ibE","summary":{"length":12.5,"time":1800}},{"shape":"_qmgR_qyjiE_ibE?","summary":{"length":7.5,"time":900}}]}}"#.utf8)
let decoded = try RouteReply.decode(trip, status: 200)
check(decoded.points.count == 3 && decoded.kilometers == 20 && decoded.hours == 0.75, "nối hai đoạn, không lặp điểm giữa")
check(decoded.usesFerry && !decoded.usesMotorway, "biết đường có phà, có cao tốc")
let towards = String(decoding: try RouteReply.request(through: [north(0), north(1)], by: .motorcycle, heading: 359.7), as: UTF8.self)
check(towards.components(separatedBy: #""heading":0"#).count == 2, "hỏi lại đường thì gửi hướng đang chạy, chỉ ở chỗ xuất phát")
let bodies = try RouteReply.Vehicle.allCases.map { String(decoding: try RouteReply.request(through: [north(0), north(1)], by: $0), as: UTF8.self) }
check(bodies[0].contains(#""costing":"motorcycle""#) && bodies[1].contains(#""costing":"motor_scooter""#) && bodies[2].contains(#""use_highways":0"#) && bodies[3].contains(#""costing":"pedestrian""#), "hỏi đúng kiểu xe")
let found = try PlaceReply.decode(Data(#"""
[{"place_id":1,"lat":"10.7780","lon":"106.7017","display_name":"Pepper Lunch, 72, Đường Lê Thánh Tôn, Phường Sài Gòn, Thành phố Hồ Chí Minh, 71016, Việt Nam"},
{"place_id":2,"lat":"10.7781","lon":"106.7018","display_name":"12/3, Đường 3 Tháng 2, Phường Ninh Kiều, Thành phố Cần Thơ, Việt Nam"},
{"place_id":3,"lat":"10.7780","lon":"106.7017","display_name":"Pepper Lunch, 72, Đường Lê Thánh Tôn, Phường Sài Gòn, Thành phố Hồ Chí Minh, 71016, Việt Nam"}]
"""#.utf8))
check(found.map(\.title) == ["Pepper Lunch", "12/3 Đường 3 Tháng 2"], "tên địa chỉ, bỏ kết quả trùng")
check(found[0].subtitle == "72 Đường Lê Thánh Tôn, Phường Sài Gòn, Thành phố Hồ Chí Minh", "bỏ mã bưu chính và tên nước")
check(PlaceReply.query(from: "26 Lý Tự Trọng, Quận 1, TP HCM") == "26 Lý Tự Trọng, TP HCM", "bỏ quận số cũ")
check(PlaceReply.query(from: "Nguyễn Huệ Q.1") == "Nguyễn Huệ, Thành phố Hồ Chí Minh", "quận số mà thiếu tên thành phố thì thêm vào")
check(PlaceReply.query(from: "Quán 3 Miền, Bình Thạnh") == "Quán 3 Miền, Bình Thạnh", "không đụng chữ khác")

print("Chỗ rẽ")
// Hai đoạn, mỗi điểm cách nhau 0,1 độ vĩ. Đoạn đầu ghé trạm, đoạn sau tới nơi.
let steps = #"""
{"trip":{"summary":{},"legs":[
{"shape":"_gjaR_gvdiE_ibE?_ibE?_ibE?","summary":{"length":33.36,"time":3600},"maneuvers":[
{"type":2,"begin_shape_index":0,"street_names":["Lê Lai"]},
{"type":10,"begin_shape_index":1,"street_names":["Lê Lợi","Đường Lê Lợi"]},
{"type":8,"begin_shape_index":1},
{"type":26,"begin_shape_index":2,"street_names":["Ngã sáu Phù Đổng"],"roundabout_exit_count":2,"bearing_before":350,"bearing_after":20},
{"type":27,"begin_shape_index":2,"street_names":["Nguyễn Trãi"],"bearing_after":80},
{"type":5,"begin_shape_index":3}]},
{"shape":"_etsR_gvdiE_ibE?_ibE?","summary":{"length":22.24,"time":3600},"maneuvers":[
{"type":1,"begin_shape_index":0},{"type":28,"begin_shape_index":1,"street_names":["Phà"]},{"type":4,"begin_shape_index":2}]}]}}
"""#
let guided = try RouteReply.decode(Data(steps.utf8), status: 200)
check(guided.points.count == 6 && guided.turns.map(\.pointIndex) == [1, 2, 3, 4, 5], "chỗ rẽ nằm đúng điểm, qua đoạn sau vẫn đúng")
check(guided.turns.map(\.kind) == [.right, .roundabout(exit: 2, angle: 90), .stop(0), .ferry, .stop(1)], "bỏ bước không phải rẽ, vòng xoay gộp làm một")
check(guided.turns.map(Wording.turn) == ["Rẽ phải vào Lê Lợi", "Vòng xoay, lối ra thứ 2 vào Nguyễn Trãi", "Tới nơi", "Lên phà", "Tới nơi"], "chữ báo rẽ")
check(guided.nextTurn(from: 0).map { $0.turn.kind == .right && abs($0.kilometers - 11.12) < 0.01 } == true, "còn bao xa tới chỗ rẽ")
check(guided.nextTurn(from: 11.13)?.turn.kind == .right && guided.nextTurn(from: 11.13)?.kilometers == 0, "tới ngã tư vẫn còn báo rẽ")
check(guided.nextTurn(from: 11.15)?.turn.pointIndex == 2, "rẽ xong thì báo chỗ kế")
check(guided.nextTurn(from: 56) == nil && decoded.nextTurn(from: 0) == nil, "hết chỗ rẽ, hoặc máy chủ không gửi chỉ dẫn")
check([0, 0.004, 0.128, 0.32, 0.98, 1.04, 3.87].map(Wording.turnDistance) == ["10 m", "10 m", "130 m", "300 m", "1 km", "1 km", "3,9 km"], "số mét tới chỗ rẽ")
let kinds: [Turn.Kind] = [.left, .right, .slightLeft, .slightRight, .sharpLeft, .sharpRight, .uTurnLeft, .uTurnRight, .straight]
    + stride(from: -180.0, through: 180, by: 30).map { .roundabout(exit: 1, angle: $0) }
check(kinds.allSatisfy { kind in
    TurnArrow.lines(for: kind)?.arrow.joined().allSatisfy { (0.5...23.5).contains($0.x) && (0.5...23.5).contains($0.y) } == true
}, "mũi tên nằm gọn trong khung")

print("Giọng đọc chỉ đường")
let nine = Date(timeIntervalSince1970: 1_798_077_600)
func turning(_ kind: Turn.Kind, _ street: String = "", at place: Int = 1) -> Turn { Turn(kind: kind, street: street, pointIndex: place) }
/// Chạy đều tới chỗ rẽ, mỗi giây một lần GPS báo. Trả về các câu đã đọc và lúc đó còn bao nhiêu mét.
@MainActor func approach(_ caller: inout TurnCaller, _ turn: Turn, from metres: Double, speed: Double) -> [String] {
    stride(from: metres, through: 0, by: -speed / 3.6).compactMap { left in
        caller.call(turn, kilometers: left / 1000, speed: speed).map { "\($0) \(Int(left / 10) * 10)" }
    }
}
var caller = TurnCaller()
check(approach(&caller, turning(.left), from: 1500, speed: 40) == ["ahead 1500", "ahead 260", "now 60"], "bắt đầu đi thì nói chỗ rẽ đầu tiên, rồi báo trước, rồi báo lúc rẽ")
var restarted = TurnCaller()
check(approach(&restarted, turning(.left), from: 500, speed: 90) == ["ahead 500", "ahead 320", "now 150"], "vừa nói lúc bắt đầu thì không nhắc lại liền")
restarted = TurnCaller()
check(approach(&restarted, turning(.left), from: 180, speed: 90) == ["ahead 180", "now 130"], "mở lại giọng đọc thì nói ngay, dù đã gần")
check(approach(&caller, turning(.right, at: 2), from: 4000, speed: 60) == ["goOn 4000", "ahead 410", "now 110"], "rẽ xong còn xa thì nói đi tiếp, chạy nhanh thì báo sớm hơn")
check(approach(&caller, turning(.left, at: 3), from: 1200, speed: 40) == ["ahead 260", "now 60"], "chỗ kế vừa vừa thì không nói đi tiếp")
check(approach(&caller, turning(.right, at: 4), from: 60, speed: 30) == ["now 50"], "hai chỗ rẽ sát nhau thì chỉ báo lúc rẽ")
check(approach(&caller, turning(.stop(0), at: 5), from: 900, speed: 60).last == "now 40", "trạm sạc thì tới gần mới báo")
var walker = TurnCaller(isOnFoot: true)
check(approach(&walker, turning(.left), from: 300, speed: 5) == ["ahead 300", "ahead 70", "now 10"], "đi bộ thì tới sát mới báo")
let foreseen = TurnCaller().upcoming([(turning(.left), 1.5), (turning(.right, at: 2), 1.56), (turning(.left, at: 3), 5.6)], speed: 40)
check(foreseen.map { "\($0.call) \($0.turn.pointIndex)" } == ["ahead 1", "ahead 1", "now 1", "now 2", "goOn 3", "ahead 3", "now 3"], "đoán đúng các câu sắp đọc để tạo tiếng trước")
check(caller.call(turning(.left, at: 6), kilometers: 0.03, speed: 0) == .now && caller.call(turning(.left, at: 6), kilometers: 0.03, speed: 0) == nil, "đứng chờ đèn ngay ngã tư thì chỉ nói một lần")
check(Wording.spoken(.ahead, turning(.right, "QL.51"), kilometers: 0.278) == "250 mét nữa, rẽ phải vào quốc lộ 51", "đọc số quốc lộ, làm tròn xuống")
check(Wording.spoken(.now, turning(.right, "Lê Lợi"), kilometers: 0.07, then: turning(.left, "Pasteur")) == "Rẽ phải vào Lê Lợi, rồi rẽ trái", "hai chỗ rẽ sát nhau thì đọc luôn chỗ sau")
check(Wording.spoken(.goOn, turning(.right), kilometers: 3.87) == "Đi tiếp 3,9 ki lô mét", "đi tiếp")
check(Wording.spoken(.ahead, turning(.stop(1)), kilometers: 0.3, isLast: true) == "300 mét nữa là tới nơi" && Wording.spoken(.now, turning(.stop(0)), kilometers: 0.04) == "Tới trạm sạc", "tới nơi, tới trạm")
check(Wording.spoken(.ahead, turning(.roundabout(exit: 1, angle: 90), "CT Quách Thị Trang"), kilometers: 0.3) == "300 mét nữa, vòng xoay, lối ra đầu tiên vào CT Quách Thị Trang", "không đổi nhầm tên không có số")
check([
    "500 mét nữa, vòng xoay, lối ra thứ 2 vào quốc lộ 51": "năm trăm mét nữa, vòng xoay, lối ra thứ hai vào quốc lộ năm mươi mốt",
    "Đi tiếp 3,9 ki lô mét": "Đi tiếp ba phẩy chín ki lô mét", "Quá tốc độ, đang chạy 105": "Quá tốc độ, đang chạy một trăm lẻ năm",
    "Rẽ phải vào 30/4, rồi rẽ trái": "Rẽ phải vào ba mươi tháng tư, rồi rẽ trái", "vào 30 Tháng 4": "vào ba mươi Tháng tư",
    "vào Hẻm 12/4": "vào Hẻm mười hai trên bốn", "vào N1A": "vào nờ một a", "vào Tỉnh lộ 10B": "vào Tỉnh lộ mười bê",
    "vào cao tốc 01": "vào cao tốc không một", "24 14 15 21 1005": "hai mươi tư mười bốn mười lăm hai mươi mốt một nghìn không trăm lẻ năm",
    "Rẽ phải vào Lê Lợi": "Rẽ phải vào Lê Lợi",
].allSatisfy { Spelling.spelled($0.key) == $0.value }, "viết số ra chữ cho giọng Quỳnh Như")
check(guided.turn(rightAfter: guided.turns[0]) == nil, "chỗ sau ở xa thì không đọc kèm")

print("Hai giọng không nói đè nhau")
var queue = SpeechQueue()
func line(_ kind: SpeechQueue.Line.Kind, _ text: String, _ second: Double) -> SpeechQueue.Line { .init(kind: kind, text: text, time: nine.addingTimeInterval(second)) }
check(queue.add(line(.turn, "300 mét nữa", 0)) && !queue.add(line(.speed, "Quá tốc độ", 1)), "đang báo rẽ thì nhắc tốc độ phải chờ")
check(queue.next(at: nine.addingTimeInterval(3))?.text == "Quá tốc độ" && queue.next(at: nine.addingTimeInterval(6)) == nil, "báo rẽ xong mới nhắc")
_ = queue.add(line(.speed, "Quá tốc độ", 10))
check(!queue.add(line(.turn, "200 mét nữa", 10.5)) && queue.add(line(.turnNow, "Rẽ phải", 11)), "câu báo trước thì chờ, câu rẽ ngay thì cắt ngang")
check(queue.next(at: nine.addingTimeInterval(13))?.text == "Quá tốc độ" && queue.next(at: nine.addingTimeInterval(16)) == nil, "rẽ xong nhắc lại tốc độ, bỏ câu báo rẽ cũ")
_ = queue.add(line(.turn, "Đi tiếp", 20)); _ = queue.add(line(.speed, "Quá tốc độ", 21))
check(queue.next(at: nine.addingTimeInterval(30)) == nil, "chờ lâu quá thì bỏ")
_ = queue.add(line(.speed, "Quá tốc độ", 40)); _ = queue.add(line(.turn, "Đi tiếp", 41))
check(!queue.dropTurns() && queue.next(at: nine.addingTimeInterval(43)) == nil, "tắt giọng báo rẽ không cắt câu nhắc tốc độ")
_ = queue.add(line(.turn, "Đi tiếp", 50))
check(queue.dropTurns() && queue.add(line(.turn, "Rẽ trái", 70)), "bị kẹt quá lâu thì nói tiếp được")

print("Hao pin theo tốc độ")
func full(_ speed: Double) -> Int { Int((100 / BatteryUse.percentPerKilometer(at: speed)).rounded()) }
check(full(40) == 250 && full(55) == 200 && full(20) == 275, "đúng số chạy thật")
check(full(50) > 200 && full(60) < 200 && full(50) + full(60) - 400 < 5, "50 tới 60 km/h quanh mức 200 km")
check(full(80) < full(70) && full(70) < full(60), "càng nhanh càng hao")
var gauge = BatteryGauge(percent: 100)
check(abs(gauge.kilometersLeft - 200) < 0.01, "chưa chạy thì tính 200 km")
for _ in 0..<1000 { gauge.ride(kilometers: 0.1, speed: 40) }
check(abs(gauge.percent - 60) < 0.01 && abs(gauge.kilometersLeft - 150) < 0.5, "100 km ở 40 km/h còn 60%, chạy được 150 km nữa")
for _ in 0..<150 { gauge.ride(kilometers: 0.1, speed: 55) }
check(abs(gauge.percent - 52.5) < 0.01 && abs(gauge.kilometersLeft - 105) < 1 && !gauge.isGuess, "chuyển sang 55 km/h thì số km còn lại tụt theo")
for _ in 0..<150 { gauge.ride(kilometers: 0.1, speed: 75) }
check(gauge.isGuess, "trên 60 km/h thì báo là tạm tính")
gauge.ride(kilometers: 500, speed: 55)
check(gauge.percent == 0 && gauge.kilometersLeft == 0, "không xuống dưới 0")

print("Đo km bằng GPS")
func fix(_ second: Double, _ metresNorth: Double, speed: Double? = nil, accuracy: Double = 5) -> Fix {
    Fix(time: nine.addingTimeInterval(second), point: GeoPoint(latitude: 10 + metresNorth / 111_190, longitude: 106), accuracy: accuracy, speed: speed)
}
var meter = RideMeter()
for second in 0...600 { _ = meter.add(fix(Double(second), Double(second) * 10, speed: 36)) }
check(abs(meter.kilometers - 6) < 0.01 && abs(meter.hours - 1.0 / 6) < 0.001 && abs(meter.averageSpeed - 36) < 0.1, "10 phút ở 36 km/h là 6 km")
for second in 601...900 { _ = meter.add(fix(Double(second), 6000 + Double(second % 7), speed: 0.4)) }
check(abs(meter.kilometers - 6) < 0.02 && abs(meter.hours - 1.0 / 6) < 0.001 && meter.speed == 0, "dừng đèn đỏ, GPS trôi thì không cộng km và giờ")
_ = meter.add(fix(901, 9000, speed: 36))
check(abs(meter.kilometers - 6) < 0.02, "GPS nhảy 3 km trong một giây thì bỏ")
_ = meter.add(fix(902, 6010, speed: 36, accuracy: 200))
check(abs(meter.kilometers - 6) < 0.02, "sai số lớn thì bỏ")
_ = meter.add(fix(903, 6030, speed: 120))
_ = meter.add(fix(904, 6040, speed: 37))
check(meter.topSpeed == 37, "một lần đo vọt lên không thành tốc độ nhanh nhất")
_ = meter.add(fix(1084, 8040, speed: 36))
check(abs(meter.kilometers - 8.04) < 0.03, "qua hầm mất sóng 3 phút vẫn cộng đủ km")

print("Chỗ đỗ xe")
/// Mỗi giây một lần GPS báo, đi thẳng lên phía bắc với các tốc độ đã cho. Trả về đang ở mét thứ mấy.
@MainActor func go(_ finder: inout ParkingFinder, from start: (second: Double, metre: Double), _ speeds: [Double]) -> (second: Double, metre: Double) {
    var (second, metre) = start
    for speed in speeds {
        second += 1
        metre += speed / 3.6
        finder.add(fix(second, metre, speed: speed), speed: speed)
    }
    return (second, metre)
}
func metre(_ parking: Parking?) -> Int? { parking.map { Int((($0.point.latitude - 10) * 111_190).rounded()) } }
var finder = ParkingFinder()
var now = go(&finder, from: (0, 0), Array(repeating: 0, count: 60) + Array(repeating: 4, count: 60))
check(finder.spot == nil, "mở app rồi đi bộ thì không phải đỗ xe")
now = go(&finder, from: now, Array(repeating: 36, count: 100) + Array(repeating: 0, count: 40) + Array(repeating: 36, count: 50))
check(metre(finder.spot) == Int(now.metre.rounded()), "dừng đèn đỏ rồi chạy tiếp thì không tính")
now = go(&finder, from: now, [20, 12, 6, 2])
let gate = now
now = go(&finder, from: now, Array(repeating: 0, count: 20))
now = go(&finder, from: now, Array(repeating: 4.5, count: 200))
check(metre(finder.spot) == Int(gate.metre.rounded()) && finder.spot?.time == nine.addingTimeInterval(gate.second), "vào quán rồi mới bấm kết thúc thì vẫn là chỗ dựng xe")
now = go(&finder, from: now, Array(repeating: 30, count: 30) + [8])
finder.add(fix(now.second + 1, 0, accuracy: 300), speed: 0)
check(metre(finder.spot) == Int(now.metre.rounded()), "xuống hầm mất sóng thì lấy chỗ cuối còn bắt được")
check(Parking(saved: finder.spot?.saved) == finder.spot && Parking(saved: nil) == nil && Parking(saved: [1]) == nil, "cất xuống máy rồi đọc lại")

print("Nhắc quá tốc độ")
var alarm = SpeedAlarm()
@MainActor func warnings(_ speeds: [Double], from second: Double) -> Int {
    speeds.enumerated().filter { alarm.shouldWarn(speed: $0.element, limit: 60, at: nine.addingTimeInterval(second + Double($0.offset))) }.count
}
check(warnings([58, 63, 59, 60], from: 0) == 0, "vọt lên một nhịp thì không nhắc")
check(warnings([62, 63, 64, 65], from: 10) == 1, "vượt thật thì nhắc một lần")
check(warnings([59, 62, 63], from: 20) == 0, "lên xuống quanh mức thì không nhắc hoài")
check(warnings([50, 62, 63], from: 30) == 1, "giảm hẳn rồi vượt lại thì nhắc tiếp")
check(warnings(Array(repeating: 70, count: 100), from: 40) == 1, "chạy quá hoài thì cách một phút mới nhắc lại")

print("Ghi chuyến")
let tripFolder = FileManager.default.temporaryDirectory.appendingPathComponent("chuyen-\(UUID().uuidString)")
let trips = TripStorage(directory: tripFolder)
var recorder = TripRecorder(trip: Trip(start: nine))
try trips.save(recorder.trip)
check(recorder.add(fix(-30, 0)) == nil && !recorder.hasSignal, "vị trí cũ từ trước lúc bấm ghi thì bỏ")
for second in 0...3600 {
    if let point = recorder.add(fix(Double(second), Double(second) * 10, speed: 36)) { try trips.append(point, to: recorder.trip.id) }
}
let crashed = trips.load()
check(crashed.recovered == [recorder.trip.id] && abs((crashed.trips.first?.kilometers ?? 0) - 36) < 0.1, "app tắt giữa chừng vẫn lấy lại được chuyến")
check(crashed.trips.first?.end == nine.addingTimeInterval(3600), "chốt giờ ở điểm cuối")
var done = recorder.finished(at: nine.addingTimeInterval(3700), percent: 86, track: trips.track(of: recorder.trip.id))
done.startPercent = 100
done.name = "  "
done.photos = [try trips.addPhoto(Data([1, 2, 3]), to: done.id)]
try trips.save(done)
check(trips.load().trips == [done] && trips.load().recovered.isEmpty, "đọc lại y như lúc lưu")
check(done.outline.count == 80 && trips.track(of: done.id).count > 3000, "hình nhỏ bỏ bớt điểm, đường đi giữ đủ")
try Data((TrackPoint(seconds: 1, point: north(0), speed: 2).line + "12,10.1").utf8).write(to: tripFolder.appendingPathComponent("cut.duong"))
check(trips.track(of: "cut").count == 1, "dòng cuối bị cắt ngang thì bỏ dòng đó")
try trips.moveToTrash(done.id)
check(trips.track(of: done.id).isEmpty, "xóa chuyến")
try trips.restore(done.id)
check(trips.load().trips == [done] && !trips.track(of: done.id).isEmpty, "hoàn tác lấy lại đủ")
let packed = try Backup.decode(Backup.encode(updated, trips: trips.backup([done]), at: nine))
let otherPhone = TripStorage(directory: tripFolder.appendingPathComponent("may-khac"))
check(try otherPhone.add(packed.trips ?? [], except: []) == [done], "nhập chuyến từ file sao lưu")
check(otherPhone.load().trips == [done] && otherPhone.track(of: done.id) == trips.track(of: done.id), "nhập xong có đủ đường đi")
check(try Data(contentsOf: otherPhone.photo(done.photos[0])) == Data([1, 2, 3]), "và đủ ảnh")
check(try otherPhone.add(packed.trips ?? [], except: [done.id]).isEmpty, "chuyến đã có thì không thêm lần nữa")
var evil = packed.trips![0]
evil.trip = Trip(id: "../x", start: nine)
evil.trip.end = nine
check(try otherPhone.add([evil], except: []).isEmpty, "mã chuyến lạ thì không nhận")
var short = TripRecorder(trip: Trip(start: nine))
try trips.save(short.trip)
_ = short.add(fix(0, 0))
check(trips.load().trips == [done], "chuyến dang dở mà chưa đi đâu thì bỏ")
try Data("{".utf8).write(to: tripFolder.appendingPathComponent("hong.json"))
check(trips.load().trips == [done] && trips.load().unreadable == 1, "một file hỏng không làm mất các chuyến khác")
try FileManager.default.removeItem(at: tripFolder)

print("Xe demo")
var saigon = Calendar(identifier: .gregorian)
saigon.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
let saturday = saigon.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 9))!
let week = DemoBike.history(.week, today: saturday, calendar: saigon)
let month = DemoBike.history(.month, today: saturday, calendar: saigon)
let sixMonths = DemoBike.history(.all, today: saturday, calendar: saigon)
check(week.days.map { Wording.column($0.date, in: .week, calendar: saigon) } == ["CN", "T2", "T3", "T4", "T5", "T6", "T7"], "tên cột 7 ngày")
check(month.days.count == 30 && Wording.column(month.days[0].date, in: .month, calendar: saigon) == "27/11", "30 ngày")
check(sixMonths.days.map { Wording.column($0.date, in: .all, calendar: saigon) } == ["Th 7", "Th 8", "Th 9", "Th 10", "Th 11", "Th 12"], "tên cột từng tháng")
check(week.kilometers == 208 && Array(month.days.suffix(7)) == week.days, "7 ngày nằm cuối 30 ngày")
check(week.days.last?.percent == DemoBike.reading.percent, "cột hôm nay khớp số pin ở tab Xe")
check(DemoBike.reading.cells.count == 23 && Wording.volts(DemoBike.reading.cells.max()!) == "3,338 V", "23 cell")
check(Wording.number(12_480) == "12.480", "số có chấm hàng nghìn")
let demoTrip = DemoBike.trip
check(demoTrip.outline.count > 50 && demoTrip.outline.last!.distance(to: GeoPoint(latitude: 10.355238, longitude: 107.0840396)) < 0.5, "đường của chuyến mẫu tới Vũng Tàu")
check(Wording.odometerGap(demoTrip.endOdometer! - demoTrip.startOdometer!, gps: demoTrip.kilometers) == "+1 km (+1,2%)", "đồng hồ xe so với GPS")
check(Wording.odometerGap(97, gps: 100) == "-3 km (-3%)" && Wording.odometerGap(5, gps: 0) == "+5 km", "đồng hồ xe báo thiếu, hoặc không có GPS")

print("Tiếng xi nhan")
func samples(_ file: Data) -> [Int] {
    let bytes = Array(file.dropFirst(44))
    return stride(from: 0, to: bytes.count, by: 2).map { Int(Int16(bitPattern: UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8)) }
}
for (name, file) in [("tích", TickSound.tick), ("tắc", TickSound.tock)] {
    let wave = samples(file), loudest = wave.map(abs).max() ?? 0
    check(file.prefix(4) == Data("RIFF".utf8) && wave.count == 2646, "tiếng \(name) dài 0,06 giây")
    check((12_000..<32_000).contains(loudest) && abs(wave.last ?? 0) < 200, "tiếng \(name) đủ to, hết thì tắt hẳn")
}
check(TickSound.tick != TickSound.tock, "tích khác tắc")

print("Sạc pin")
check(abs(Charging.hours(from: 32, to: 80, watts: 900) - 3.627) < 0.01, "từ 32% tới 80% ở 900 W")
check(abs(Charging.hours(from: 32, to: 80, watts: 900) - 2 * Charging.hours(from: 32, to: 80, watts: 1800)) < 0.001, "sạc nhanh gấp đôi thì mất nửa thời gian")
check(Charging.hours(from: 78, to: 50, watts: 900) == 0, "pin đã quá mức muốn sạc")
check(Wording.chargingTime(3.627) == "khoảng 3 giờ 40 phút" && Wording.chargingTime(0.01) == "khoảng 10 phút", "giờ sạc chẵn 10 phút")
check(BatteryHealth(capacity: 80, cycles: 0).isGood && !BatteryHealth(capacity: 79, cycles: 0).isGood, "mốc 80% dung lượng")
let lateCharge = saigon.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 23, minute: 30))!
var balance = BalancePlan(weeks: 1, last: lateCharge)
let nextCharge = saigon.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 19))!
check(balance.due(calendar: saigon) == nextCharge && Wording.day(nextCharge, calendar: saigon) == "Thứ Bảy, 2/1", "tuần sau, 7 giờ tối")
check(!balance.isDue(at: nextCharge.addingTimeInterval(-20 * 3600), calendar: saigon) && balance.isDue(at: nextCharge.addingTimeInterval(-10 * 3600), calendar: saigon), "sáng ngày tới kỳ là báo tới kỳ")
check(balance.alerts(after: lateCharge, count: 2, calendar: saigon) == [nextCharge, nextCharge.addingTimeInterval(7 * 86400)], "nhắc kỳ này rồi kỳ sau")
check(balance.alerts(after: nextCharge.addingTimeInterval(10 * 86400), count: 1, calendar: saigon) == [nextCharge.addingTimeInterval(14 * 86400)], "quên bấm đã sạc thì kỳ sau vẫn nhắc")
balance.weeks = 3
check(balance.due(calendar: saigon) == nextCharge.addingTimeInterval(14 * 86400), "đổi chu kỳ thành 3 tuần")

print("Ẩn hiện thanh tab")
/// Kéo qua từng chỗ, trả về thanh tab đang ẩn hay không.
func isHidden(after offsets: [Double], end: Double = 600) -> Bool {
    var rule = BarRule(), hidden = false
    for offset in offsets { hidden = rule.moved(to: .init(offset: offset, end: end)) ?? hidden }
    return hidden
}
check(!isHidden(after: [0, 6, 14]) && isHidden(after: [0, 6, 14, 22, 40]), "kéo xuống một đoạn mới ẩn")
check(isHidden(after: [0, 60, 200, 194]) && !isHidden(after: [0, 60, 200, 195, 180]), "kéo lên một đoạn mới hiện")
check(isHidden(after: [0, 200, 180, 186, 200]), "đang hiện, kéo xuống lại thì ẩn")
check(isHidden(after: [0, 200, 195, 205, 198, 206]), "tay rung thì không chớp")
check(!isHidden(after: [0, 300, 560, 595]) && !isHidden(after: [0, 300, 560, 640, 612, 600]), "tới đáy thì hiện, nảy lại cũng không ẩn")
check(!isHidden(after: [0, 200, 100, 4]) && !isHidden(after: [0, -60, -20, 0]), "về đầu trang thì hiện")
check(!isHidden(after: [0, 14, 28], end: 30) && !isHidden(after: [0, 0], end: 0), "trang ngắn thì không ẩn")

print("Cách viết")
var hanoi = Calendar(identifier: .gregorian)
hanoi.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
var sample = Trip(start: ISO8601DateFormatter().date(from: "2026-12-13T07:05:00+07:00")!)
sample.end = sample.start.addingTimeInterval(8100)
check(Wording.tripTitle(sample, calendar: hanoi) == "Chuyến buổi sáng" && Wording.tripDay(sample, calendar: hanoi) == "Chủ Nhật, 13/12/2026", "tên và ngày của chuyến")
check(Wording.clock(sample.start, calendar: hanoi) == "07:05" && Wording.clock(sample.end!, calendar: hanoi) == "09:20", "giờ đi, giờ tới")
sample.end = sample.start.addingTimeInterval(4 * 86400)
sample.name = " Xuyên Việt "
check(Wording.tripTitle(sample, calendar: hanoi) == "Xuyên Việt" && Wording.tripDay(sample, calendar: hanoi) == "13/12 đến 17/12/2026", "chuyến nhiều ngày")
check(Wording.batteryLeft(BatteryGauge(percent: 60)) == "Pin khoảng 60%, còn chạy được 120 km", "pin lúc đang chạy")
check(Wording.batteryLeft(BatteryGauge(percent: 20), needed: 60) == "Pin khoảng 20%, chỉ còn 40 km, không đủ tới nơi", "pin không đủ tới nơi")
check(Wording.rangeLeft(BatteryGauge(percent: 60)) == "Còn chạy được khoảng 120 km", "km pin còn lại")
check(Wording.speed(41.79) == "41,8 km/h" && Wording.speed(60) == "60 km/h", "tốc độ")
check(Wording.kilometers(0.34) == "340 m" && Wording.kilometers(3.44) == "3,4 km" && Wording.kilometers(5) == "5 km", "km ngắn")
check(Wording.kilometers(9.97) == "10 km" && Wording.kilometers(1234.4) == "1.234 km", "km dài")
check(Wording.hours(0.5) == "30 phút" && Wording.hours(2) == "2 giờ" && Wording.hours(2.025) == "2 giờ 2 phút" && Wording.hours(0) == "1 phút", "giờ chạy")
let evening = ISO8601DateFormatter().date(from: "2026-12-24T18:20:00+07:00")!
let spot = Parking(point: north(0.42 / 111.19), time: evening)
check(Wording.parking(spot, from: north(0), now: evening.addingTimeInterval(3600), calendar: hanoi) == "Cách 420 m · đỗ lúc 18:20", "chỗ đỗ xe")
check(Wording.parking(spot, from: nil, now: evening.addingTimeInterval(8 * 3600), calendar: hanoi) == "Đỗ hôm qua lúc 18:20", "đỗ từ hôm qua")
check(Wording.parking(spot, from: spot.point, now: evening.addingTimeInterval(3 * 86400), calendar: hanoi) == "Cách 10 m · đỗ 24/12 lúc 18:20", "đỗ mấy ngày trước")
check(Wording.verdict(.enough(left: 81.2)) == "Đủ pin, tới nơi còn khoảng 81 km", "câu báo pin")

await testBikeLink()

print(failures == 0 ? "Đạt hết" : "Hỏng \(failures) chỗ")
exit(failures == 0 ? 0 : 1)
