import Foundation

/// Thử cách hiểu số của xe theo DuBike, rồi cho xe giả hỏng ở từng bước xem app có báo đúng chỗ không.
@MainActor
func testBikeLink() async {
    print("Số của xe theo DuBike")
    var read = BikeTelemetry()
    let summary = try? read.take(FakeRadio.dashboard(left: 1), from: .dashboard)
    check(summary == "78%, 75,2 V, 12.480 km", "khối đồng hồ 41 byte")
    check(read.dashboard?.turn == .left && read.dashboard?.motorTemperature == 41 && read.dashboard?.kilometersLeft == 148, "xi nhan, nhiệt, km còn lại")
    check(read.isOn == true && read.batteryTemperature == 33, "đang bật, nhiệt pin lấy tạm từ khối đồng hồ")
    check((try? read.take(FakeRadio.dashboard(state: 1, length: 33), from: .dashboard)) != nil && read.dashboard?.kilometersLeft == nil && read.isOn == false, "khối 33 byte của xe đời cũ")
    check(failure(FakeRadio.dashboard(length: 32), .dashboard) == .tooShort(32), "khối ngắn quá thì báo")
    check(failure(FakeRadio.dashboard(percent: 201, voltage: 4_000), .dashboard) == .strange("pin % 201, điện áp 4.000"), "số vô lý thì báo, không hiện như thật")
    check(failure(FakeRadio.dashboard(voltage: .nan), .dashboard) != nil, "số hỏng thì báo")
    check((try? read.take(FakeRadio.battery, from: .battery)) == "78%, 75,2 V, 23 cell", "mục pin")
    check(read.battery?.cells.count == 23 && read.battery?.cells.min() == 3264 && read.battery?.cells.max() == 3278, "cell đổi ra mV")
    check(read.batteryTemperature == 32 && read.battery?.cycles == 62 && read.battery?.isCharging == false, "nhiệt pin trung bình 4 cảm biến, số chu kỳ")
    check((try? read.take(FakeRadio.info + Data([0]), from: .info)) == "Firmware 1.15" && read.info?.odometer == 12480.4, "thông tin xe, có byte 0 ở cuối")
    check(percent(#"{"voltage":75,"soc":0.85}"#) == 85 && percent(#"{"voltage":75,"soc":{"percent":"61"}}"#) == 61, "pin dạng phân số, dạng chữ")
    check(percent(#"{"voltage":75,"soc":1.2}"#) == 1 && percent(#"{"voltage":75,"cycles":"nan","cellVols":[1e300]}"#) == nil, "pin gần cạn, số khổng lồ không làm văng app")
    check(failure(Data(#"{"v":75}"#.utf8), .battery) == .unknownKeys(["v"]), "JSON lạ thì báo có những tên nào")
    check(failure(Data([1, 2, 3]), .battery) == .notJSON && failure(Data(), .info) == .empty, "không phải JSON, hoặc rỗng")
    check([UInt8](DuBike.clockValue(Date(timeIntervalSince1970: 0x6a01_0203))) == [3, 2, 1, 0x6a], "giờ gửi cho xe, byte thấp trước")
    check(FoundBike(id: UUID(), name: "Quantum S1").looksLikeBike && FoundBike(id: UUID(), services: [DuBike.infoService.uppercased()]).looksLikeBike && !FoundBike(id: UUID(), name: "Tai nghe").looksLikeBike, "nhận ra xe theo tên hoặc dịch vụ")

    print("Nối xe giả")
    await good()
    await powerAndTurn()
    await refused()
    await silent()
    await clock()
    await search()
    await broken()
    await reconnect()
    await pauseAndForget()
    await replies()
}

@MainActor private func failure(_ data: Data, _ channel: BikeChannel) -> PacketError? {
    var read = BikeTelemetry()
    do { _ = try read.take(data, from: channel) } catch { return read == BikeTelemetry() ? error : nil }
    return nil
}

@MainActor private func percent(_ json: String) -> Int? {
    var read = BikeTelemetry()
    _ = try? read.take(Data(json.utf8), from: .battery)
    return read.percent
}

// MARK: Từng cảnh

/// Mỗi cảnh một chỗ cất riêng, một giây rút còn 2 phần nghìn giây.
@MainActor private func make(_ radio: FakeRadio, saved: Bool = false) -> BikeLink {
    let name = "thu-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: name)!
    if saved {
        store.set(radio.nearby[0].id.uuidString, forKey: "xe-that-ma")
        store.set(true, forKey: "xe-that-dang-dung")
    }
    return BikeLink(radio: radio, store: store, second: .milliseconds(2))
}

@MainActor private func wait(_ what: String, until isTrue: () -> Bool) async {
    for _ in 0..<2000 {
        if isTrue() { return check(true, what) }
        try? await Task.sleep(for: .milliseconds(1))
    }
    check(false, what)
}

@MainActor private func good() async {
    let radio = FakeRadio(), link = make(radio)
    link.resume()
    check(link.phase == .off, "chưa từng nối thì mở app không tự nối")
    link.start()
    await wait("đọc được hết 9 bước") { LinkStep.allCases.allSatisfy { if case .done = link.marks[$0] { true } else { false } } }
    check(link.phase == .live && link.telemetry.percent == 78 && link.telemetry.lock == .locked, "ra đúng số")
    check(!radio.writes.contains(DuBike.clock), "đọc được rồi thì không ghi gì lên xe")
    let report = link.report(app: "1.7", phone: "thử")
    check(report.contains("Pin: được, 78%, 75,2 V, 23 cell") && report.contains("6d2eb205-6f9b-4ecf-bb1b-a5fad127c66c tự gửi"), "bản ghi có kết quả và danh sách mục")
    check(!report.contains("VIN123") && !report.contains("RP8TEST") && report.contains(#""vin":"(giấu)""#), "bản ghi giấu số khung, số máy")
    await link.honk()
    check(radio.writes == [DuBike.beep], "bấm Tìm xe thì xe nhận lệnh")
    link.stop()
    check(link.phase == .off && link.telemetry.isEmpty && !radio.isConnected && link.marks.isEmpty, "thôi nối thì về xe demo")
}

@MainActor private func powerAndTurn() async {
    let radio = FakeRadio(), link = make(radio)
    var power: [Bool] = [], turns: [TurnSide?] = []
    link.powerChanged = { power.append($0) }
    link.turnChanged = { turns.append($0) }
    link.start()
    await wait("nối được") { link.telemetry.dashboard != nil }
    check(power.isEmpty, "lần đọc đầu không báo xe vừa bật")
    radio.send(FakeRadio.dashboard(state: 1), from: .dashboard)
    radio.send(FakeRadio.dashboard(state: 1), from: .dashboard)
    radio.send(FakeRadio.dashboard(state: 3, right: 1), from: .dashboard)
    check(power == [false, true] && turns == [.right], "báo tắt, bật và xi nhan đúng một lần")
    radio.connectError = .timeout(15)
    radio.drop()
    await wait("rớt kết nối thì xi nhan tắt") { turns == [.right, nil] }
    check(link.telemetry.percent == 78 && link.lastHeard != nil, "rớt rồi vẫn giữ số cuối")
    radio.packets = [:]
    radio.connectError = nil
    await wait("nối lại mà chưa đọc được thì không hiện số cũ như số mới") { link.phase == .live && link.telemetry.isEmpty }
    link.stop()
}

@MainActor private func refused() async {
    let radio = FakeRadio(), link = make(radio)
    for channel in BikeChannel.allCases { radio.refusals[channel] = .refused(5) }
    link.start()
    await wait("xe đòi đăng nhập thì ghi rõ ở từng mục") {
        BikeChannel.allCases.allSatisfy { link.marks[LinkStep($0)] == .failed(LinkError.refused(5).message) }
    }
    check(link.phase == .live && link.telemetry.percent == nil, "vẫn báo đã nối, không bịa số pin")
    radio.refusals = [.battery: .refused(5)]
    await wait("mục khác đọc được") { (radio.asks[.info] ?? 0) >= 12 }
    check((radio.asks[.battery] ?? 0) <= 4, "mục bị từ chối thì không hỏi dồn")
    radio.refusals = [:]
    await wait("sau đó xe chịu trả lời thì đọc được, khỏi nối lại") { link.telemetry.battery != nil && radio.connects == 1 }
    link.stop()
}

@MainActor private func silent() async {
    let radio = FakeRadio(), link = make(radio)
    radio.packets = [.battery: Data("rác".utf8), .info: FakeRadio.info]
    radio.missing = [.lock]
    link.start()
    await wait("đăng ký được mà xe không gửi thì báo") { link.marks[.dashboard] == .failed("Đã đăng ký nhận nhưng xe chưa gửi gì") }
    check(link.marks[.battery] == .failed(PacketError.notJSON.message) && link.marks[.lock] == .failed("Xe không có mục này"), "mục hỏng, mục thiếu báo riêng")
    check(link.marks[.info] == .done("Firmware 1.15") && link.telemetry.odometer == 12480.4, "mục còn lại vẫn đọc")
    check(link.report(app: "", phone: "").contains("Pin (4 byte): 72 c3 a1 63"), "gói lạ vào bản ghi dạng hex")
    link.stop()
}

@MainActor private func clock() async {
    let radio = FakeRadio(), link = make(radio)
    radio.needsClock = true
    link.start()
    await wait("không ra gì thì gửi giờ như DuBike rồi đọc lại") { link.telemetry.battery != nil }
    check(radio.writes == [DuBike.clock], "chỉ gửi giờ một lần")
    link.stop()
}

@MainActor private func search() async {
    let radio = FakeRadio(), link = make(radio)
    let far = FoundBike(id: UUID(), name: "Quantum xa", strength: -90)
    radio.nearby.append(far)
    link.start()
    await wait("thấy hai xe thì hỏi") { link.phase == .choosing }
    check(link.choices.map(\.name) == ["DATBIKE-TEST", "Quantum xa"], "xe gần đứng trước")
    link.start(with: far)
    await wait("chọn xe thì nối luôn") { link.phase == .live }
    link.stop()

    radio.nearby = [FoundBike(id: UUID(), name: "Tai nghe", strength: -40), FoundBike(id: UUID())]
    link.searchAgain()
    await wait("không thấy xe thì báo") { link.phase == .failed }
    check(link.marks[.find] == .failed("Dò 15 giây không thấy xe, chỉ thấy 2 thiết bị khác") && link.choices.map(\.name) == ["Tai nghe"], "kèm danh sách để tự chọn")

    radio.nearby = []
    radio.heldByOtherApp = FoundBike(id: UUID(), name: "Quantum")
    link.start()
    await wait("app khác đang giữ xe vẫn nối được") { link.phase == .live }
    link.stop()
}

@MainActor private func broken() async {
    let radio = FakeRadio(), link = make(radio)
    radio.power = .bluetoothOff
    link.start()
    await wait("tắt Bluetooth") { link.phase == .failed && link.marks[.bluetooth] == .failed("Bluetooth của iPhone đang tắt") }
    radio.power = nil
    radio.connectError = .timeout(15)
    link.start()
    await wait("nối không được thì dừng ở bước Nối") { link.phase == .failed && link.marks[.connect] == .failed("Chờ 15 giây không thấy trả lời") }
    check(link.marks[.services] == nil && radio.connects == 1, "bước sau để trống, không tự thử lại")
    radio.connectError = nil
    radio.missing = Set(BikeChannel.allCases)
    link.start()
    await wait("xe không có mục nào của DuBike") { link.phase == .failed && link.marks[.services] == .failed("Thấy 2 dịch vụ nhưng không có mục nào của DuBike") }
    check(link.saved == nil, "xe chưa đọc được thì chưa lưu")
}

@MainActor private func reconnect() async {
    let radio = FakeRadio(), link = make(radio, saved: true)
    link.resume()
    await wait("xe đã lưu thì mở app là tự nối") { link.telemetry.battery != nil }
    link.setForeground(false)
    radio.drop()
    await wait("rớt giữa chừng thì tự nối lại, kể cả khi app ẩn") { radio.connects == 2 && link.phase == .live }
    radio.connectError = .timeout(15)
    radio.drop()
    await wait("nối lại hỏng 5 lần thì thôi") { link.phase == .failed && radio.connects == 7 }
    link.stop()
}

@MainActor private func pauseAndForget() async {
    let radio = FakeRadio(), store = UserDefaults(suiteName: "thu-\(UUID().uuidString)")!
    func open() -> BikeLink { BikeLink(radio: radio, store: store, second: .milliseconds(2)) }
    let link = open()
    link.start()
    await wait("nối được trước khi tạm ngắt") { link.telemetry.battery != nil }
    link.pause()
    check(link.phase == .paused && !radio.isConnected && link.telemetry.percent == 78, "tạm ngắt thì nhả xe, còn giữ số cuối")
    check(!link.marks.values.contains(.running), "không còn bước nào ghi đang chờ")
    link.setForeground(true)
    try? await Task.sleep(for: .milliseconds(40))
    check(link.phase == .paused && radio.connects == 1, "chưa rời app thì không tự nối")
    link.setForeground(false)
    try? await Task.sleep(for: .milliseconds(40))
    check(link.phase == .paused && radio.connects == 1, "app ẩn thì vẫn nhả xe")
    link.setForeground(true)
    await wait("mở lại app thì tự nối") { link.phase == .live && radio.connects == 2 }

    link.pause()
    let relaunched = open()
    relaunched.resume()
    await wait("tạm ngắt rồi tắt hẳn app, mở lại cũng tự nối") { relaunched.phase == .live }
    relaunched.stop()
    check(relaunched.phase == .off && relaunched.saved?.name == "DATBIKE-TEST", "ngắt kết nối thì vẫn nhớ xe")
    let afterStop = open()
    afterStop.resume()
    afterStop.setForeground(false)
    afterStop.setForeground(true)
    check(afterStop.phase == .off, "ngắt kết nối rồi thì mở lại app không tự nối")
    afterStop.start()
    await wait("bấm Nối lại thì nối xe đã nhớ") { afterStop.phase == .live }
    check(afterStop.marks[.find] == .done("Xe đã lưu DATBIKE-TEST"), "không phải dò lại")
    afterStop.forget()
    check(afterStop.phase == .off && afterStop.saved == nil && open().saved == nil && !radio.isConnected, "quên xe thì xóa khỏi máy")
}

@MainActor private func replies() async {
    let replies = Replies()
    do {
        try await replies.wait(for: "đọc", seconds: 0) {}
        check(false, "quá giờ")
    } catch {
        check(error as? LinkError == .timeout(0), "quá giờ thì báo")
    }
    replies.finish("đọc")
    do {
        try await replies.wait(for: "đọc", seconds: 5) { replies.finish("mục khác"); replies.finish("đọc") }
        check(true, "trả lời ngay lập tức vẫn nhận, trả lời trễ không làm văng app")
    } catch {
        check(false, "trả lời ngay lập tức")
    }
}
