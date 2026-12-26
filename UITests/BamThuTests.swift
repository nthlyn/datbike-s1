import CoreLocation
import XCTest

/// Bấm thử app như người dùng, trên iPhone giả lập. Ảnh chụp từng bước nằm ở /tmp/anh.
@MainActor
final class BamThuTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// Bài nào hỏng thì chụp màn hình lúc hỏng, và ghi lại những gì app đang hiện.
    override func tearDown() async throws {
        guard (testRun?.failureCount ?? 0) > 0 else { return }
        shoot("loi-\(invocation?.selector.description ?? "")")
        print("DANG-HIEN", app.state.rawValue, app.debugDescription)
    }

    /// Thanh tab ẩn khi kéo trang xuống, nên có lúc phải kéo ngược lên cho nó hiện ra.
    private func openTab(_ name: String) {
        let tab = app.buttons[name]
        XCTAssert(tab.waitForExistence(timeout: 5), "không thấy tab \(name)")
        if !tab.isHittable {
            drag(from: 0.45, to: 0.6)
            sleep(1)
        }
        tab.tap()
    }

    /// Mở một mục trong Cài đặt.
    private func openSetting(_ name: String) {
        openTab("Cài đặt")
        // Đang mở mục khác thì bấm lại tab là về danh mục.
        if app.buttons["Về Cài đặt"].exists { app.buttons["Cài đặt"].tap() }
        let row = app.buttons[name]
        XCTAssert(row.waitForExistence(timeout: 5), "không thấy mục \(name)")
        row.tap()
        XCTAssert(app.buttons["Về Cài đặt"].waitForExistence(timeout: 5), "không mở được mục \(name)")
        usleep(500_000)
    }

    /// Kéo chậm rồi giữ lại, để trang không trôi tiếp. 0 là mép trên màn hình, 1 là mép dưới.
    private func drag(from start: Double, to end: Double) {
        func point(_ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)) }
        point(start).press(forDuration: 0.05, thenDragTo: point(end), withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    // Dat Bike Vũng Tàu, cửa hàng công khai của hãng.
    private let shop = "(10.355238,107.0840396,15)"

    func test1MoLanDau() {
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
        XCTAssert(allow.waitForExistence(timeout: 10), "có hỏi quyền vị trí")
        shoot("1-hoi-vi-tri")
        allow.tap()
        XCTAssert(app.buttons["Ghi chuyến mới"].waitForExistence(timeout: 5), "mở app vào Chuyến đi")
        openTab("Bản đồ")
        XCTAssert(app.buttons["Lưu chỗ này"].waitForExistence(timeout: 5))
        sleep(5)
        shoot("1-lan-dau")
    }

    func test1zChamChoTrong() {
        launch(at: "(10.7769,106.7009,16)")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
        sleep(1)
        XCTAssert(app.buttons["Lưu chỗ này"].exists, "chạm chỗ trống không sao")
    }

    func test2ChamGhimSuaXoa() {
        launch(at: shop)
        tapPinAtCenter()
        XCTAssert(app.staticTexts["Dat Bike Vũng Tàu"].waitForExistence(timeout: 5), "chạm ghim mở thẻ trạm")
        shoot("2-the-tram")

        app.buttons["Sửa"].tap()
        let note = app.textFields["Ghi chú"]
        XCTAssert(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Hang xe")
        sleep(1)
        shoot("2-dang-go")
        app.buttons["Xong"].tap()
        XCTAssert(app.staticTexts["Hang xe"].waitForExistence(timeout: 5), "ghi chú hiện trước tên")

        app.buttons["Sửa"].tap()
        app.buttons["Xóa trạm"].tap()
        let undo = app.buttons["Hoàn tác"]
        XCTAssert(undo.waitForExistence(timeout: 3))
        shoot("2-da-xoa")
        XCTAssertFalse(app.buttons["Chỉ đường"].exists)
        undo.tap()
        XCTAssert(app.staticTexts["Hang xe"].waitForExistence(timeout: 5), "hoàn tác lấy lại trạm đã sửa")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)).tap()
        XCTAssert(app.buttons["Lưu chỗ này"].waitForExistence(timeout: 5), "chạm chỗ trống đóng thẻ")

        app.terminate()
        launch(at: shop)
        tapPinAtCenter()
        XCTAssert(app.staticTexts["Hang xe"].waitForExistence(timeout: 5), "mở lại app vẫn còn chỗ đã sửa")
    }

    func test3LuuChoMoi() {
        launch(at: "(10.7769,106.7009,16)")
        app.buttons["Lưu chỗ này"].tap()
        let name = app.textFields["Tên"]
        XCTAssert(name.waitForExistence(timeout: 5), "lưu xong mở luôn phần sửa")
        XCTAssertEqual(name.value as? String, "Trạm mới")
        app.buttons["Quán nước"].tap()
        app.buttons["Xong"].tap()
        XCTAssert(app.buttons["Chỉ đường"].waitForExistence(timeout: 5))
        shoot("3-tram-moi")
        openSetting("Hành trình và dữ liệu")
        XCTAssert(app.staticTexts["51"].waitForExistence(timeout: 5), "đếm thêm một trạm")
    }

    func test4GhimGop() {
        // Giữa hai trạm cách nhau hơn 200 m, mức 13 thì gộp làm một.
        launch(at: "(23.16354,105.40867,13)")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(4)
        shoot("4-tach-ghim")
        XCTAssert(app.buttons["Lưu chỗ này"].exists, "chạm ghim gộp thì phóng to, không mở thẻ")
    }

    func test5TimTram() {
        launch(at: shop)
        app.textFields["Tìm trạm hoặc địa chỉ"].tap()
        app.textFields["Tìm trạm hoặc địa chỉ"].typeText("da lat")
        let found = app.staticTexts["Dalat Joy Hotel"]
        XCTAssert(found.waitForExistence(timeout: 5))
        sleep(1)
        shoot("5-dang-tim")
        found.tap()
        XCTAssert(app.buttons["Chỉ đường"].waitForExistence(timeout: 5))
        sleep(3)
        shoot("5-tim-ra")
    }

    /// Từ chợ Bến Thành tới cửa hàng Dat Bike Vũng Tàu, hỏi máy chủ tìm đường thật.
    func test6ChiDuong() {
        // Đường thật từ chợ Bến Thành qua ngã rẽ đầu tiên, và một điểm trước vòng xoay Nguyễn Hữu Thọ.
        let road = [
            (10.771984, 106.698372), (10.771686, 106.697875), (10.770127, 106.694102),
            (10.768452, 106.69509),
        ]
        let roundabout = (10.722788, 106.700893)
        move(to: 10.7721, 106.6983)
        launch(at: shop)
        tapPinAtCenter()
        app.buttons["Chỉ đường"].tap()
        let start = app.buttons["Bắt đầu"]
        XCTAssert(start.waitForExistence(timeout: 40), "tìm được đường")
        let battery = app.sliders["Pin hiện có"]
        battery.adjust(toNormalizedSliderPosition: 1)
        XCTAssert(verdict.label.hasPrefix("Đủ pin"), verdict.label)
        sleep(3)
        shoot("6-du-pin")
        battery.adjust(toNormalizedSliderPosition: 0.15)
        XCTAssert(verdict.label.hasPrefix("Thiếu pin"), verdict.label)
        sleep(4)
        shoot("6-thieu-pin")

        XCTAssert(start.waitForExistence(timeout: 20))
        start.tap()
        let end = app.buttons["Kết thúc"]
        XCTAssert(end.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Cài đặt"].exists, "đang chạy thì ẩn thanh tab")
        sleep(4)
        shoot("6-bat-dau")
        // Chạy theo đường thật: qua ngã rẽ đầu tiên thì băng báo rẽ phải chuyển sang chỗ kế.
        XCTAssert(turn.waitForExistence(timeout: 5), "có băng báo rẽ")
        let first = turnText
        XCTAssert(first.contains("Rẽ "), turn.label)
        // App ẩn đi vẫn phải đọc chỗ rẽ. Chạy 90 km/h nên giọng nhắc tốc độ cũng nói, xem thứ tự trong log.
        XCUIDevice.shared.press(.home)
        ride(along: road, metres: 25)
        app.activate()
        sleep(1)
        shoot("6-re-xong")
        XCTAssertNotEqual(turnText, first, "rẽ xong thì báo chỗ kế: \(turn.label)")
        move(to: roundabout.0, roundabout.1)
        sleep(3)
        shoot("6-vong-xoay")
        XCTAssert(turn.label.contains("Vòng xoay"), turn.label)
        let voice = app.buttons["Đọc chỉ dẫn"]
        XCTAssert(voice.isSelected, "giọng đọc mở sẵn")
        voice.tap()
        XCTAssertFalse(voice.isSelected, "bấm loa thì tắt giọng")
        sleep(1)
        shoot("6-tat-giong")
        voice.tap()
        XCTAssert(voice.isSelected)
        sleep(3)
        // Đi thẳng xuống phía nam, không theo đường: app phải hỏi lại đường.
        for step in 1...3 {
            move(to: 10.7721 - Double(step) * 0.002, 106.6983)
            sleep(1)
        }
        shoot("6-di-lech")
        for step in 1...4 {
            move(to: 10.7661 - Double(step) * 0.0001, 106.6983)
            sleep(1)
        }
        sleep(3)
        shoot("6-dang-chay")
        XCTAssertFalse(turn.label.hasPrefix("Đi lệch đường"), "có đường mới thì báo rẽ tiếp: \(turn.label)")
        end.tap()
        XCTAssert(app.buttons["Chỉ đường"].waitForExistence(timeout: 5), "kết thúc thì về thẻ trạm")
        sleep(1)
        shoot("6-ket-thuc")
    }

    func test9TimDiaChi() {
        move(to: 10.7721, 106.6983)
        launch(at: "(10.7769,106.7009,14)")
        let search = app.textFields["Tìm trạm hoặc địa chỉ"]
        search.tap()
        search.typeText("Bệnh viện Chợ Rẫy")
        let ask = app.buttons["Tìm địa chỉ “Bệnh viện Chợ Rẫy”"]
        XCTAssert(ask.waitForExistence(timeout: 5))
        ask.tap()
        let found = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Nguyễn Chí Thanh'")).firstMatch
        XCTAssert(found.waitForExistence(timeout: 25), "ra địa chỉ")
        sleep(1)
        shoot("9-dia-chi")
        found.tap()
        XCTAssert(app.buttons["Chỉ đường"].waitForExistence(timeout: 5))
        sleep(3)
        shoot("9-the-dia-chi")
        app.buttons["Chỉ đường"].tap()
        XCTAssert(app.buttons["Bắt đầu"].waitForExistence(timeout: 40))
        sleep(3)
        shoot("9-duong-toi-dia-chi")
        app.buttons["Đóng chỉ đường"].tap()
        XCTAssert(app.textFields["Tìm trạm hoặc địa chỉ"].waitForExistence(timeout: 5))
    }

    /// Lưu một trạm giả nằm ngay trên đường đi Vũng Tàu (đường Rừng Sác), rồi hạ pin cho app phải gợi ý ghé.
    func test6zGheSac() {
        move(to: 10.7721, 106.6983)
        launch(at: "(10.4917,106.8710,15)")
        app.buttons["Lưu chỗ này"].tap()
        XCTAssert(app.buttons["Xong"].waitForExistence(timeout: 5))
        app.buttons["Xong"].tap()
        let search = app.textFields["Tìm trạm hoặc địa chỉ"]
        search.tap()
        search.typeText("dat bike vung tau")
        let shop = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Dat Bike Vũng Tàu'")).firstMatch
        XCTAssert(shop.waitForExistence(timeout: 5))
        shop.tap()
        app.buttons["Chỉ đường"].tap()
        XCTAssert(app.buttons["Bắt đầu"].waitForExistence(timeout: 40), "tìm được đường")
        app.sliders["Pin hiện có"].adjust(toNormalizedSliderPosition: 0.35)
        XCTAssert(app.staticTexts["Ghé sạc: Trạm mới"].waitForExistence(timeout: 5), verdict.label)
        sleep(6)
        shoot("6z-ghe-sac")
        app.buttons["Bắt đầu"].tap()
        let next = app.descendants(matching: .any)
            .containing(NSPredicate(format: "label CONTAINS 'Ghé sạc sau'")).firstMatch
        XCTAssert(next.waitForExistence(timeout: 5), "đang chạy thì nhắc trạm sắp ghé")
        sleep(3)
        shoot("6z-dang-chay")
        app.buttons["Kết thúc"].tap()
    }

    func test7DoiTab() {
        launch(at: shop)
        openTab("Cài đặt")
        let first = app.buttons["SmartKey"], back = app.buttons["Về Cài đặt"]
        XCTAssert(first.waitForExistence(timeout: 5))
        sleep(1)
        shoot("7-cai-dat")
        let sections = ["SmartKey", "Kết nối xe", "Hành trình và dữ liệu", "Giọng đọc", "Về app", "Thông báo và cảnh báo"]
        for (index, name) in sections.enumerated() {
            openSetting(name)
            XCTAssertFalse(first.exists, "mở \(name) thì không còn thấy danh mục")
            shoot("7-muc-\(index + 1)")
            if index == 0 {
                back.tap()
                XCTAssert(first.waitForExistence(timeout: 3), "bấm mũi tên thì về danh mục")
            }
        }
        XCTAssert(app.staticTexts["Nhắc khi vượt 70 km/h"].exists)
        app.buttons["60 km/h"].tap()
        XCTAssert(app.staticTexts["Nhắc khi vượt 60 km/h"].waitForExistence(timeout: 3), "đổi mức tốc độ")
        app.swipeRight()
        sleep(1)
        XCTAssert(first.isHittable, "đang ở trong một mục thì vuốt phải là về danh mục")
        app.swipeRight()
        sleep(1)
        XCTAssert(app.buttons["Ghi chuyến mới"].isHittable, "vuốt phải về Hành trình, không vào bản đồ")
        app.swipeLeft()
        sleep(1)
        XCTAssert(first.isHittable, "vuốt trái qua Cài đặt")
        app.swipeRight()
        sleep(1)
        app.swipeRight()
        sleep(1)
        XCTAssert(app.buttons["Xem lúc đang sạc"].isHittable, "vuốt phải nữa thì qua Pin, bỏ qua bản đồ")
        app.swipeLeft()
        sleep(1)
        XCTAssert(app.buttons["Ghi chuyến mới"].isHittable, "vuốt trái từ Pin cũng bỏ qua bản đồ")
        app.swipeRight()
        sleep(1)
        app.swipeRight()
        sleep(1)
        XCTAssert(app.buttons["Bật xe"].isHittable, "rồi tới Xe")
        app.swipeRight()
        sleep(1)
        XCTAssert(app.buttons["Bật xe"].isHittable, "vuốt quá tab đầu thì đứng yên, không bật xe")

        shoot("7-xe")

        openTab("Bản đồ")
        sleep(1)
        XCTAssert(app.buttons["Lưu chỗ này"].isHittable)
        shoot("7-ban-do")
        app.swipeLeft()
        sleep(1)
        XCTAssert(app.buttons["Lưu chỗ này"].isHittable, "kéo trên bản đồ là dời bản đồ")
        openTab("Hành trình")
        sleep(1)
        XCTAssert(app.buttons["Ghi chuyến mới"].isHittable, "từ bản đồ bấm qua Hành trình")
        XCTAssertFalse(app.buttons["Lưu chỗ này"].isHittable, "bản đồ đã ẩn")
        shoot("7-hanh-trinh")
    }

    /// Ghi một chuyến ngắn trên đường công cộng, rồi xem chi tiết, viết ghi chú, xóa và hoàn tác.
    func testAGhiChuyen() {
        move(to: 10.7721, 106.6983)
        launch(at: shop)
        openTab("Hành trình")
        XCTAssert(app.buttons["Ghi chuyến mới"].waitForExistence(timeout: 5))
        app.buttons["Ghi chuyến mới"].tap()
        let stop = app.buttons["Đang ghi, bấm để dừng"]
        XCTAssert(stop.waitForExistence(timeout: 5))
        let battery = app.sliders["Pin hiện có"]
        battery.adjust(toNormalizedSliderPosition: 0.95)
        // Kéo gần hết bề ngang: chỉ đổi số pin, không được chuyển tab.
        battery.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).press(
            forDuration: 0.1, thenDragTo: battery.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
        sleep(1)
        shoot("a-keo-pin")
        XCTAssert(stop.isHittable, "kéo pin không chuyển tab")
        XCTAssertFalse(app.buttons["Xuất file"].exists)
        XCTAssertLessThan(battery.normalizedSliderPosition, 0.5, "kéo pin vẫn ăn")
        battery.adjust(toNormalizedSliderPosition: 0.8)
        func ride(_ steps: any Sequence<Int>) {
            for step in steps {
                move(to: 10.7721 + Double(step) * 0.00012, 106.6983)
                sleep(1)
            }
        }
        ride(1...12)
        // Ra màn hình chính, chạy tới rồi quay lại đúng chỗ cũ. GPS mà ngừng khi app ẩn thì sẽ hụt đoạn này.
        XCUIDevice.shared.press(.home)
        ride(13...26)
        ride((12...25).reversed())
        app.activate()
        sleep(1)
        shoot("a-mo-lai")
        XCTAssert(stop.waitForExistence(timeout: 10), "mở lại vẫn đang ghi")
        let range = app.descendants(matching: .any)["pin-uoc-tinh"].firstMatch
        XCTAssert(range.waitForExistence(timeout: 5))
        XCTAssert(range.label.contains("chạy được"), range.label)
        shoot("a-dang-ghi")
        stop.tap()
        XCTAssert(app.staticTexts["Đã lưu chuyến và chỗ đỗ xe"].waitForExistence(timeout: 5))
        XCTAssert(trip.waitForExistence(timeout: 5), "chuyến mới vào danh sách")
        let metres = trip.label.components(separatedBy: ", ").last.flatMap { Int($0.replacingOccurrences(of: " m", with: "")) }
        XCTAssertGreaterThan(metres ?? 0, 400, "app ẩn vẫn ghi đủ km: \(trip.label)")
        sleep(3)
        shoot("a-danh-sach")
        trip.tap()

        let note = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Ghi chú' AND elementType IN {49, 52}")).firstMatch
        XCTAssert(note.waitForExistence(timeout: 5), "mở chi tiết")
        sleep(3)
        shoot("a-chi-tiet")
        note.tap()
        note.typeText("Chay thu")
        sleep(1)
        shoot("a-dang-go")
        app.buttons["Xong"].tap()
        app.buttons["Quay lại"].tap()
        XCTAssert(trip.waitForExistence(timeout: 5))
        trip.tap()
        XCTAssert(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Chay thu", "ghi chú còn nguyên")

        app.buttons["Xóa chuyến"].tap()
        let undo = app.buttons["Hoàn tác"]
        XCTAssert(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(trip.exists)
        undo.tap()
        XCTAssert(trip.waitForExistence(timeout: 5), "hoàn tác lấy lại chuyến")

        app.terminate()
        app.launch()
        openTab("Hành trình")
        XCTAssert(trip.waitForExistence(timeout: 5), "mở lại app vẫn còn chuyến")
    }

    /// Dùng chuyến vừa ghi ở bài trước.
    func testBThemAnh() {
        launch(at: shop)
        openTab("Hành trình")
        XCTAssert(trip.waitForExistence(timeout: 5))
        trip.tap()
        let add = app.buttons["Thêm ảnh"]
        XCTAssert(add.waitForExistence(timeout: 5))
        add.tap()
        sleep(5)
        shoot("b-chon-anh")
        let picture = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssert(picture.waitForExistence(timeout: 10))
        // Khung chọn ảnh là của hệ thống, không cho bấm thẳng vào từng món, nên bấm theo chỗ trên màn hình.
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        shoot("b-da-chon")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.153)).tap()
        let added = app.buttons["Ảnh 1"]
        XCTAssert(added.waitForExistence(timeout: 15), "ảnh vào chuyến")
        sleep(2)
        shoot("b-co-anh")
        added.tap()
        XCTAssert(app.buttons["Xóa ảnh"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("b-xem-anh")
        app.buttons["Đóng ảnh"].tap()
        XCTAssert(added.waitForExistence(timeout: 5))
    }

    /// Tải giọng thật về, nghe thử. Mất bao lâu để tạo một câu thì xem dòng GIONG trong log.
    func testBzGiongDoc() {
        app.launch()
        openSetting("Giọng đọc")
        let download = app.buttons["Tải"]
        XCTAssert(download.waitForExistence(timeout: 5))
        shoot("d-chua-tai")
        download.tap()
        XCTAssert(app.buttons["Thôi"].waitForExistence(timeout: 5))
        sleep(3)
        shoot("d-dang-tai")
        let listen = app.buttons["Nghe thử"]
        XCTAssert(listen.waitForExistence(timeout: 240), "tải xong")
        shoot("d-tai-xong")
        listen.tap()
        sleep(14)
        app.terminate()
        app.launch()
        openSetting("Giọng đọc")
        XCTAssert(listen.waitForExistence(timeout: 5), "mở lại app vẫn còn giọng")
        listen.tap()
        sleep(5)
    }

    /// Sau cùng thì xóa giọng.
    func testDXoaGiong() {
        app.launch()
        openSetting("Giọng đọc")
        app.buttons["Xóa"].tap()
        shoot("d-hoi-xoa")
        app.buttons["Xóa giọng"].tap()
        XCTAssert(app.buttons["Tải"].waitForExistence(timeout: 5))
    }

    /// Chạy xe một đoạn, dựng xe, đi bộ ra xa rồi mới bấm kết thúc: chỗ đỗ phải là chỗ dựng xe. Rồi đi bộ quay lại.
    func testCChoDoXe() {
        let parked = (10.7709, 106.695973), away = (10.77072, 106.69554)
        move(to: 10.771984, 106.698372)
        launch(at: "(10.7769,106.7009,15)")
        openTab("Hành trình")
        app.buttons["Ghi chuyến mới"].tap()
        let stop = app.buttons["Đang ghi, bấm để dừng"]
        XCTAssert(stop.waitForExistence(timeout: 5))
        openTab("Bản đồ")
        XCTAssert(app.buttons["Lưu chỗ này"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Xem chỗ đỗ xe"].exists, "đang chạy thì không hiện nút chỗ đỗ xe")
        openTab("Hành trình, đang ghi")
        ride(along: [(10.771984, 106.698372), (10.771686, 106.697875), parked], metres: 20)
        for second in 1...18 {
            // Nhích vài phân, vì báo y chỗ cũ thì máy giả lập có thể bỏ qua.
            report(parked.0 + Double(second % 2) * 0.000001, parked.1, speed: 0, course: -1)
            sleep(1)
        }
        ride(along: [parked, away], metres: 2.7)
        stop.tap()
        XCTAssert(app.staticTexts["Đã lưu chuyến và chỗ đỗ xe"].waitForExistence(timeout: 5))

        openTab("Bản đồ")
        let open = app.buttons["Xem chỗ đỗ xe"]
        XCTAssert(open.waitForExistence(timeout: 5))
        sleep(3)
        shoot("c-nut-cho-do")
        open.tap()
        XCTAssert(app.staticTexts["Xe đỗ ở đây"].waitForExistence(timeout: 5))
        let place = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'đỗ lúc'")).firstMatch
        XCTAssertNotNil(place.label.wholeMatch(of: #/Cách [456]0 m · đỗ lúc \d\d:\d\d/#), place.label)
        sleep(3)
        shoot("c-cho-do-xe")

        app.buttons["Đi tới xe"].tap()
        let start = app.buttons["Bắt đầu"]
        XCTAssert(start.waitForExistence(timeout: 40), "tìm được đường đi bộ")
        XCTAssertFalse(app.sliders["Pin hiện có"].exists, "đi bộ thì không hỏi pin")
        sleep(3)
        shoot("c-duong-di-bo")
        start.tap()
        let end = app.buttons["Kết thúc"]
        XCTAssert(end.waitForExistence(timeout: 5))
        sleep(3)
        shoot("c-dang-di-bo")
        ride(along: [away, parked], metres: 5)
        XCTAssert(app.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS 'Tới nơi rồi'"))
            .firstMatch.waitForExistence(timeout: 5))
        end.tap()
        XCTAssert(app.staticTexts["Xe đỗ ở đây"].waitForExistence(timeout: 5), "đi bộ không làm đổi chỗ đỗ xe")
        app.buttons["Đóng chỗ đỗ xe"].tap()
        XCTAssert(app.buttons["Lưu chỗ này"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        openTab("Bản đồ")
        XCTAssert(open.waitForExistence(timeout: 10), "mở lại app vẫn nhớ chỗ đỗ")

        openTab("Xe")
        app.buttons["Xe ở xa"].tap()
        XCTAssert(app.staticTexts["pin lúc 18:20"].waitForExistence(timeout: 5))
        sleep(1)
        // Nút tròn trên bản đồ cũng tên này nhưng đang ẩn. Nút của tab Xe thì dài gần hết màn hình.
        let jump = app.buttons.matching(identifier: "Xem chỗ đỗ xe").allElementsBoundByIndex.first {
            $0.frame.width > 200
        }
        XCTAssertNotNil(jump)
        jump?.tap()
        XCTAssert(app.staticTexts["Xe đỗ ở đây"].waitForExistence(timeout: 5), "từ tab Xe nhảy thẳng tới chỗ đỗ")
        sleep(3)
        shoot("c-tu-tab-xe")
        app.buttons["Hú còi"].tap()
        XCTAssert(app.staticTexts["Lại gần xe rồi thử lại"].waitForExistence(timeout: 3))
    }

    /// Tab Xe, tab Pin, SmartKey và chuyến mẫu: đều là xe demo, chưa nối gì với xe thật.
    func testFXeDemo() {
        app.launch()
        openTab("Xe")
        XCTAssert(app.buttons["Đã khóa cổ"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("f-xe")
        app.buttons["Bật xe"].tap()
        XCTAssert(app.buttons["Đang bật"].waitForExistence(timeout: 3))
        app.buttons["Khóa cổ"].tap()
        XCTAssert(app.staticTexts["Tắt xe trước rồi mới khóa được"].waitForExistence(timeout: 3))
        shoot("f-xe-dang-bat")
        app.buttons["Đang bật"].tap()
        app.buttons["Khóa cổ"].tap()
        XCTAssert(app.buttons["Đã khóa cổ"].waitForExistence(timeout: 3))
        app.buttons["Xe ở xa"].tap()
        XCTAssert(app.buttons["Xem chỗ đỗ xe"].waitForExistence(timeout: 3))
        sleep(5)
        shoot("f-xe-o-xa")
        app.buttons["Chưa ghép"].tap()
        XCTAssert(app.buttons["Ghép"].waitForExistence(timeout: 3))
        sleep(1)
        shoot("f-chua-ghep")

        openTab("Pin")
        XCTAssert(app.staticTexts["Chưa có số liệu pin"].waitForExistence(timeout: 3))
        sleep(1)
        shoot("f-pin-chua-ghep")
        app.buttons["Ghép với xe"].tap()
        app.buttons["Ghép"].tap()
        XCTAssert(app.buttons["Bật xe"].waitForExistence(timeout: 3))

        openTab("Pin")
        XCTAssert(app.buttons["7 ngày"].waitForExistence(timeout: 3))
        sleep(4)
        shoot("f-pin-7-ngay")
        app.buttons["30 ngày"].tap()
        sleep(1)
        shoot("f-pin-30-ngay")
        app.buttons["Tất cả"].tap()
        sleep(1)
        shoot("f-pin-tat-ca")
        app.swipeUp()
        sleep(1)
        shoot("f-pin-ben-duoi")
        app.swipeDown()
        app.swipeDown()
        sleep(1)
        let cell = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Cell 23,'")).firstMatch
        XCTAssertFalse(cell.exists, "chưa bấm thì không hiện từng cell")
        app.buttons["Xem 23 cell"].tap()
        XCTAssert(cell.waitForExistence(timeout: 3))
        sleep(1)
        shoot("f-tung-cell")
        reveal(app.buttons["Ẩn 23 cell"])
        app.buttons["Ẩn 23 cell"].tap()
        XCTAssert(app.buttons["Xem 23 cell"].waitForExistence(timeout: 3))
        XCTAssert(cell.waitForNonExistence(timeout: 3))
        app.swipeDown()
        app.swipeDown()

        app.buttons["Xem lúc đang sạc"].tap()
        let alert = app.switches["Báo khi tới 80%"]
        XCTAssert(alert.waitForExistence(timeout: 3))
        sleep(1)
        shoot("f-dang-sac")
        app.buttons["Sạc tới 50%"].tap()
        XCTAssert(app.switches["Báo khi tới 50%"].waitForExistence(timeout: 3), "chọn mức sạc 50%")
        sleep(1)
        shoot("f-sac-50")
        XCTAssert(app.staticTexts["900 W"].exists)
        app.buttons["Sạc nhanh"].tap()
        XCTAssert(app.staticTexts["1.800 W"].waitForExistence(timeout: 3))
        sleep(1)
        shoot("f-sac-nhanh")
        app.buttons["Xem lúc thường"].tap()
        app.buttons["Xem lúc đang sạc"].tap()
        XCTAssert(app.staticTexts["900 W"].waitForExistence(timeout: 3), "lần sạc sau tự về sạc thường")

        openSetting("SmartKey")
        let nearby = app.switches["Bật xe khi lại gần"]
        nearby.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(nearby.value as? String, "0")
        shoot("f-smartkey")
        app.buttons["Về Cài đặt"].tap()
        let row = app.buttons["SmartKey"]
        XCTAssert(row.waitForExistence(timeout: 3))
        XCTAssertEqual(row.value as? String, "Chỉ tắt khi đi xa", "danh mục hiện đúng đang bật gì")
        openSetting("Hành trình và dữ liệu")
        XCTAssert(app.switches["Tự ghi hành trình"].exists)

        openTab("Hành trình")
        let sample = app.buttons.matching(NSPredicate(format: "label CONTAINS 'chuyến mẫu'")).firstMatch
        XCTAssert(sample.waitForExistence(timeout: 5))
        sleep(1)
        shoot("f-hanh-trinh")
        sample.tap()
        XCTAssert(app.staticTexts["Chuyến mẫu của xe demo"].waitForExistence(timeout: 5))
        sleep(5)
        shoot("f-chuyen-mau")
        app.swipeUp()
        sleep(1)
        shoot("f-chuyen-mau-duoi")
        app.buttons["Xóa chuyến"].tap()
        let undo = app.buttons["Hoàn tác"]
        XCTAssert(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(sample.exists)
        undo.tap()
        XCTAssert(sample.waitForExistence(timeout: 5), "hoàn tác lấy lại chuyến mẫu")
    }

    /// Nhắc sạc cân bằng cell: phần này chạy thật, nên chờ tới lúc iPhone hiện thông báo.
    func testGNhacSac() {
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-thu-nhac-sau", "10"]
        app.launch()
        openTab("Pin")
        let toggle = app.switches["Nhắc sạc cân bằng cell"]
        XCTAssert(toggle.waitForExistence(timeout: 5))
        for _ in 1...3 { app.swipeUp(velocity: .fast) }
        sleep(1)
        shoot("g-chua-bat")
        XCTAssertEqual(toggle.value as? String, "0", "lúc đầu chưa bật")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let allow = phone.buttons["Allow"]
        XCTAssert(allow.waitForExistence(timeout: 10), "hỏi quyền gửi thông báo")
        allow.tap()
        let done = app.buttons["Vừa sạc xong"]
        XCTAssert(done.waitForExistence(timeout: 5))
        for _ in 1...2 { app.swipeUp(velocity: .fast) }
        app.buttons["Mỗi 3 tuần"].tap()
        XCTAssert(app.buttons["Mỗi 3 tuần"].isSelected)
        sleep(1)
        shoot("g-da-bat")
        let banner = phone.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Tới kỳ sạc cân bằng pin'")).firstMatch
        XCTAssert(banner.waitForExistence(timeout: 25), "tới giờ thì iPhone báo, kể cả khi app đang mở")
        shoot("g-thong-bao")
        sleep(6)

        app.terminate()
        app.launchArguments = []
        app.launch()
        openTab("Pin")
        XCTAssert(app.buttons["Mỗi 3 tuần"].waitForExistence(timeout: 5), "mở lại app vẫn còn bật")
        XCTAssert(app.buttons["Mỗi 3 tuần"].isSelected, "vẫn nhớ chu kỳ")
        for _ in 1...3 { app.swipeUp(velocity: .fast) }
        done.tap()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Kỳ sau: '")).firstMatch
            .waitForExistence(timeout: 3))
        shoot("g-vua-sac-xong")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssert(done.waitForNonExistence(timeout: 3), "tắt thì giấu phần còn lại")
    }

    /// Xi nhan và thông báo bật tắt của xe demo.
    func testHXiNhan() {
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func notice(_ text: String) -> XCUIElement {
            phone.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        app.launch()
        openSetting("Thông báo và cảnh báo")
        let reports = app.switches["Báo khi xe bật hoặc tắt"]
        XCTAssert(reports.waitForExistence(timeout: 5))
        shoot("h-cai-dat")
        reports.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let allow = phone.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        sleep(1)
        XCTAssertEqual(reports.value as? String, "1")

        openTab("Xe")
        app.buttons["Bật xe"].tap()
        XCTAssert(notice("Xe vừa bật").waitForExistence(timeout: 8), "bật xe thì iPhone báo")
        shoot("h-vua-bat")
        sleep(6)
        app.buttons["Xi nhan phải"].tap()
        let arrow = app.descendants(matching: .any)["Đang xi nhan phải"].firstMatch
        XCTAssert(arrow.waitForExistence(timeout: 3))
        for step in 1...4 {
            shoot("h-xi-nhan-\(step)")
            usleep(150_000)
        }
        app.buttons["Xi nhan trái"].tap()
        XCTAssert(app.descendants(matching: .any)["Đang xi nhan trái"].firstMatch.waitForExistence(timeout: 3))
        app.buttons["Đang bật"].tap()
        XCTAssert(notice("Xe vừa tắt").waitForExistence(timeout: 8), "tắt xe thì iPhone báo")
        shoot("h-vua-tat")
        XCTAssertFalse(app.descendants(matching: .any)["Đang xi nhan trái"].firstMatch.exists, "tắt xe thì xi nhan tắt theo")
    }

    /// Nối xe thật, thử bằng xe giả vì iPhone giả lập không có Bluetooth. Ba lúc: không thấy xe, xe đòi đăng nhập, đọc được.
    func testINoiXe() {
        func shown(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        app.launchArguments = ["-xe-gia", "khong-thay-xe"]
        app.launch()
        openTab("Xe")
        XCTAssert(app.buttons["Nối xe thật"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("i-moi-noi")
        app.buttons["Nối xe thật"].tap()
        XCTAssert(shown("Dò 15 giây không thấy xe").waitForExistence(timeout: 25))
        XCTAssert(app.buttons["Tai nghe, sóng -47 dBm"].exists, "có danh sách để tự chọn")
        sleep(1)
        shoot("i-khong-thay-xe")
        app.buttons["Về xe demo"].tap()
        XCTAssert(app.buttons["Nối xe thật"].waitForExistence(timeout: 3))

        app.terminate()
        app.launchArguments = ["-xe-gia", "doi-dang-nhap"]
        app.launch()
        openTab("Xe")
        app.buttons["Nối xe thật"].tap()
        XCTAssert(shown("Đã nối, chưa có số").waitForExistence(timeout: 10))
        XCTAssert(shown("DuBike không có bước này").waitForExistence(timeout: 10))
        sleep(1)
        shoot("i-doi-dang-nhap")
        openTab("Pin")
        XCTAssert(app.buttons["Mở tab Xe"].waitForExistence(timeout: 3), "không đọc được thì không hiện số demo")
        sleep(1)
        shoot("i-pin-chua-doc-duoc")

        app.terminate()
        app.launchArguments = ["-xe-gia", "tot"]
        app.launch()
        openTab("Xe")
        XCTAssert(shown("Pin 78%, xe báo còn 148 km").waitForExistence(timeout: 10), "mở lại app thì tự nối")
        sleep(1)
        shoot("i-doc-duoc")
        app.swipeUp()
        app.buttons["Chép kết quả"].tap()
        XCTAssert(shown("Đã chép, dán vào chat cho Claude").waitForExistence(timeout: 3))
        shoot("i-chep-ket-qua")
        openTab("Pin")
        XCTAssert(shown("23 cell").waitForExistence(timeout: 3))
        sleep(1)
        shoot("i-pin")
        openTab("Xe")
        app.buttons["Về xe demo"].tap()
        XCTAssert(app.buttons["Đã khóa cổ"].waitForExistence(timeout: 3))
    }

    /// Mục Kết nối xe: nối lại, tạm ngắt, ngắt, quên xe. Thử trên xe giả trước, quên xe rồi thì tới xe demo.
    func testJKetNoi() {
        /// Tab khác cũng có nút trùng tên, nên chỉ lấy nút đang nằm trong màn hình.
        func button(_ title: String) -> XCUIElement? {
            let screen = app.frame
            return app.buttons.matching(identifier: title).allElementsBoundByIndex.first {
                let frame = $0.frame
                return frame.minX >= 0 && frame.maxX <= screen.maxX && $0.isHittable
            }
        }
        func tap(_ title: String, line: UInt = #line) {
            for _ in 0..<20 {
                if let found = button(title) { return found.tap() }
                usleep(300_000)
            }
            XCTFail("không thấy nút \(title)", line: line)
        }
        func waits(for title: String, line: UInt = #line) {
            for _ in 0..<20 where button(title) == nil { usleep(300_000) }
            XCTAssertNotNil(button(title), "không thấy nút \(title)", line: line)
        }
        func forget() {
            tap("Quên xe")
            let question = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Quên xe này?'")).firstMatch
            XCTAssert(question.waitForExistence(timeout: 3), "phải hỏi lại trước khi quên")
            sleep(1)
            shoot("j-hoi-quen-xe")
            app.buttons.matching(identifier: "Quên xe").allElementsBoundByIndex.last?.tap()
        }

        app.launchArguments = ["-xe-gia", "tot"]
        app.launch()
        openTab("Xe")
        if app.buttons["Nối xe thật"].waitForExistence(timeout: 3) { app.buttons["Nối xe thật"].tap() }
        XCTAssert(app.buttons["Chép kết quả"].waitForExistence(timeout: 10))
        openSetting("Kết nối xe")
        waits(for: "Tạm ngắt")
        sleep(1)
        shoot("j-dang-noi")
        tap("Tạm ngắt")
        waits(for: "Nối lại")
        sleep(1)
        shoot("j-tam-ngat")
        openTab("Xe")
        sleep(1)
        shoot("j-tab-xe-tam-ngat")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        openTab("Cài đặt")
        waits(for: "Tạm ngắt")
        tap("Ngắt kết nối")
        waits(for: "Nối lại")
        XCTAssertNil(button("Ngắt kết nối"))
        sleep(1)
        shoot("j-da-ngat")
        tap("Nối lại")
        waits(for: "Ngắt kết nối")
        forget()

        // Hết xe đã lưu thì mục này là của xe demo.
        waits(for: "Tạm ngắt")
        sleep(5)
        shoot("j-xe-demo")
        tap("Tạm ngắt")
        waits(for: "Nối lại")
        openTab("Xe")
        sleep(1)
        shoot("j-xe-demo-tam-ngat")
        tap("Nối lại")
        XCTAssert(app.buttons["Bật xe"].exists)
        openTab("Cài đặt")
        forget()
        waits(for: "Ghép với xe")
        sleep(1)
        shoot("j-chua-ghep")
        tap("Ghép với xe")
        waits(for: "Tạm ngắt")
    }

    /// Kéo trang xuống thì thanh tab ẩn, kéo ngược lên hoặc tới đáy thì hiện.
    func testKAnThanhTab() {
        app.launch()
        openTab("Pin")
        app.buttons["Xem lúc đang sạc"].tap()
        sleep(1)
        let tab = app.buttons["Cài đặt"]
        XCTAssert(tab.isHittable)
        drag(from: 0.6, to: 0.4)
        sleep(1)
        shoot("k-keo-xuong")
        XCTAssertFalse(tab.isHittable, "kéo xuống thì ẩn")
        drag(from: 0.45, to: 0.5)
        sleep(1)
        shoot("k-keo-len")
        XCTAssert(tab.isHittable, "kéo lên thì hiện")
        drag(from: 0.6, to: 0.45)
        sleep(1)
        XCTAssertFalse(tab.isHittable, "kéo xuống nữa thì lại ẩn")
        for _ in 0..<4 { app.swipeUp(velocity: .fast) }
        sleep(1)
        shoot("k-toi-day")
        XCTAssert(tab.isHittable, "tới đáy thì tự hiện")
        drag(from: 0.4, to: 0.6)
        drag(from: 0.6, to: 0.5)
        sleep(1)
        XCTAssertFalse(tab.isHittable)
        app.swipeRight()
        sleep(1)
        XCTAssert(tab.isHittable, "qua tab khác thì hiện")
    }

    func test8XuatNhapFile() {
        launch(at: shop)
        openSetting("Hành trình và dữ liệu")
        app.buttons["Xuất file"].tap()
        sleep(4)
        shoot("8-xuat")
        let save = app.buttons["Save"].firstMatch
        XCTAssert(save.waitForExistence(timeout: 30), "mở chỗ lưu file")
        save.tap()
        // Lần chạy trước đã để lại file cùng tên thì iPhone hỏi ghi đè.
        if app.buttons["Replace"].waitForExistence(timeout: 2) { app.buttons["Replace"].tap() }
        XCTAssert(app.staticTexts["Đã lưu file"].waitForExistence(timeout: 10))

        app.buttons["Nhập file"].tap()
        sleep(4)
        shoot("8-nhap")
        let file = app.cells.containing(NSPredicate(format: "label CONTAINS 'datbike-s1'")).firstMatch
        // iPhone giả lập có lúc mở chỗ "Recents" còn trống, phải tự qua "Browse".
        if !file.waitForExistence(timeout: 5), app.buttons["Browse"].exists { app.buttons["Browse"].tap() }
        XCTAssert(file.waitForExistence(timeout: 10), "thấy file vừa lưu")
        // Chờ trang chọn file đứng yên rồi mới bấm.
        sleep(3)
        shoot("8-thay-file")
        // Bấm vào hình của file. Trang chọn file là của iPhone, trên máy giả lập có lúc bấm không ăn thì bấm lại.
        let replace = app.buttons["Thay hết"]
        for _ in 1...4 where file.exists && !replace.exists {
            print("CHON-FILE", file.frame)
            file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
            sleep(4)
        }
        shoot("8-da-chon-file")
        XCTAssert(replace.waitForExistence(timeout: 10), "hỏi trước khi thay")
        shoot("8-hoi-lai")
        replace.tap()
        XCTAssert(app.buttons["Hoàn tác"].firstMatch.waitForExistence(timeout: 5), "nhập xong hoàn tác được")
        sleep(1)
        shoot("8-da-nhap")
    }

    // MARK: Đồ dùng chung

    /// Kéo trang tới khi thấy trọn nút, không nằm dưới thanh tab hay sát mép trên.
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<10 {
            let frame = element.frame
            if frame.maxY > app.frame.maxY - 110 {
                drag(from: 0.65, to: 0.4)
            } else if frame.minY < 70 {
                drag(from: 0.4, to: 0.65)
            } else {
                break
            }
            usleep(600_000)
        }
    }

    private var trip: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chuyến ' AND label != 'Chuyến đi'")).firstMatch
    }

    private var turn: XCUIElement {
        app.descendants(matching: .any)["bao-re"].firstMatch
    }

    /// Bỏ số mét ở đầu, chỉ lấy "Rẽ phải vào ...".
    private var turnText: String {
        turn.label.components(separatedBy: " m, ").last ?? ""
    }

    private var verdict: XCUIElement {
        app.descendants(matching: .any)["pin-du-hay-thieu"].firstMatch
    }

    private func move(to latitude: Double, _ longitude: Double) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: latitude, longitude: longitude))
    }

    /// Chạy dọc theo đường, mỗi giây đi thêm `metres`, có báo tốc độ và hướng như GPS thật.
    private func ride(along road: [(Double, Double)], metres: Double) {
        for (a, b) in zip(road, road.dropFirst()) {
            let north = (b.0 - a.0) * 111_190, east = (b.1 - a.1) * 111_190 * cos(a.0 * .pi / 180)
            let steps = max(1, Int((hypot(north, east) / metres).rounded()))
            let course = (atan2(east, north) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
            for step in 1...steps {
                let share = Double(step) / Double(steps)
                report(a.0 + (b.0 - a.0) * share, a.1 + (b.1 - a.1) * share, speed: metres, course: course)
                sleep(1)
            }
        }
    }

    /// Một lần GPS báo, có đủ tốc độ (mét mỗi giây) và hướng.
    private func report(_ latitude: Double, _ longitude: Double, speed: Double, course: Double) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: 5, horizontalAccuracy: 5, verticalAccuracy: 5,
            course: course, courseAccuracy: course < 0 ? -1 : 5, speed: speed, speedAccuracy: 0.5, timestamp: .now))
    }

    private func launch(at camera: String) {
        app.launchArguments = ["-khung-nhin", camera]
        app.launch()
        openTab("Bản đồ")
        XCTAssert(app.buttons["Lưu chỗ này"].waitForExistence(timeout: 10))
        sleep(3)
    }

    /// Mũi ghim nằm đúng giữa màn hình, thân ghim cao hơn 18 điểm.
    private func tapPinAtCenter() {
        sleep(1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: 0, dy: -18)).tap()
    }

    private func shoot(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/anh")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }
}
