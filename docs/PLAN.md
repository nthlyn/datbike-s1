# App iPhone cho xe Dat Bike Quantum S1

App tự dùng của Lin, thay app hãng để dùng hằng ngày. App hãng chỉ còn để cập nhật firmware và gọi hỗ trợ.
Gom lại ngày 24/12/2026 từ buổi bàn tối 23/12.

File đi kèm: `mau_giao_dien.html` (trang demo bấm được: phần Kế hoạch và phần App mẫu 4 tab; trạm trong đó là trạm bịa vì trang demo để công khai), `tram_sac.json` (50 trạm sạc của Lin, mỗi trạm có `loai`).

## Vì sao làm
- ThatBike và EVBike Connect thừa tính năng, giao diện rối, phần hay phải trả tiền; EVBike chỉ giữ chuyến đi 14 ngày.
- Hai thứ app khác không có: bản đồ trạm sạc cá nhân (chỗ nào đã lưu là chỗ cho sạc, không cần đánh dấu "không cho") và hành trình lưu lại làm kỷ niệm.

## Thứ tự làm (Lin duyệt 24/12)
Đợt nào xong là xài được đợt đó. Thiết kế dữ liệu đủ cho cả 5 đợt ngay từ đầu. Lúc đầu tab nào chưa làm thì chưa hiện; từ 26/12 Lin muốn xem đủ giao diện nên tab Xe và Pin hiện bằng số của 1 xe demo.

| Đợt | Có gì | Tab |
|---|---|---|
| 1 | 50 trạm có sẵn, ghim theo loại, lưu/sửa/xóa, tìm trạm, sao lưu ra file. Xong 24/12 | Bản đồ, Cài đặt |
| 2 | Chỉ đường trong app: đường đi, km, giờ, đủ/sát/thiếu pin (kéo chọn % pin bằng tay), gợi ý ghé sạc, tìm địa chỉ, bản đồ chạy theo xe và tự hỏi lại đường khi đi lệch. Báo rẽ làm sau, ở đợt 5. Google Maps chỉ còn hiện khi máy chủ tìm đường hỏng | |
| 3 | Bấm ghi chuyến, ảnh, ghi chú, chi tiết chuyến, cảnh báo tốc độ bằng GPS. Lúc chạy, app tự tính km pin còn lại theo tốc độ GPS, số % pin nhập tay (Lin duyệt 24/12) | + Hành trình |
| 4 | Đang gác (Lin chốt 24/12), % pin vẫn kéo tay. Nối xe: pin (đọc % thật để tính km còn lại chuẩn hơn), bật/tắt, khóa cổ, hú còi, lịch sử pin, giờ xe, tự ghi chuyến, thử sạc nhanh, nút cho Trung tâm điều khiển | + Xe, Pin |
| Xe demo | Giao diện của đợt 4 và 5 với số bịa, bấm không đụng tới xe thật (Lin xin 26/12). Chi tiết ở mục Xe demo | + Xe, Pin |
| 5 | Băng báo rẽ, giọng đọc lúc chỉ đường và chỗ đỗ xe bằng GPS, làm trước đợt 4 vì không cần nối xe (24/12). Còn lại: tự bật/tắt khi gần/xa | |

## Quy tắc cứng
- Bản đồ, trạm sạc, hành trình KHÔNG được phụ thuộc Bluetooth.
- Không đụng firmware / OTA của xe.
- Tự tắt chỉ khi xe đứng yên; tự bật chỉ khi vừa từ xa quay lại.
- Sạc nhanh 1800W không bao giờ tự động: chỉ nút bấm tay hiện lúc đang sạc, lần sau về 900W (Lin hay sạc nhờ quán, sợ quá tải ổ điện).
- Không nhồi thêm tính năng ngoài plan. Đã BỎ: lọc loại trạm, trạm đối tác, giờ mở cửa, "khóa luôn khi đi xa", báo rẽ trên đồng hồ xe (phải cài phần mềm khác vào màn hình xe), chế độ giữ nền, hẹn giờ, đo sóng, ra-đa, mẹo Phím tắt.
- Repo này công khai (từ 26/12): không đưa mật khẩu, mã đăng nhập xe, số khung, chuyến đi thật hay vị trí nhà vào.

## Giao diện
- Tối giản và rõ. Bám theo `mau_giao_dien.html`. Lin thích bo tròn, chê bản cũ "mập" vì thành phần to quá: giữ tròn, thu nhỏ, viền mảnh, chữ từ 14px, vùng chạm từ 44px (nút nhìn nhỏ hơn được).
- Bo góc theo thang của Matte Sculpt (https://stringers.io/en/styles/matte-sculpt/, Lin chốt 24/12): khung ngang hết màn và khung nổi 26, ô chia ba 24, ô trong danh sách 22, ô nhập 16, đầu cột biểu đồ 3; nút, thanh tab, thanh chọn bo hết cỡ. Chỉ lấy bo góc, không lấy màu và chữ của mẫu đó.
- Tông xanh rêu, hiệu ứng kính SwiftUI thật. Thanh tab nổi 5 icon tô đặc, không chữ, dài bằng các thẻ: Xe (cam), Pin (xanh lá), Bản đồ (xanh dương), Hành trình (vàng), Cài đặt (tím). Tới bản 1.7 thì Bản đồ còn nằm trong Hành trình; 26/12 Lin muốn 5 tab cho thanh dài ra, cân đối. Thanh tab có sẵn của iOS 26 không tô riêng màu icon chưa chọn được, nên tự vẽ bằng `glassEffect` (`TabBar` trong `App/RootView.swift`).
- Kéo trang xuống thì thanh tab ẩn, kéo ngược lên, tới đáy hoặc qua tab khác thì hiện lại (Lin xin 26/12). Ở bản đồ thì luôn hiện.
- Vuốt trái/phải để chuyển tab, từ Pin qua thẳng Hành trình. Bản đồ thì phải bấm mới vào, vì kéo ở đó là dời bản đồ (Lin góp ý 24/12, sau khi cài bản 1.2). Kéo thanh % pin không được chuyển tab.
- Xóa trạm nằm trong Sửa. Xóa trạm hay chuyến đều có "Hoàn tác" 6 giây.
- Tab Xe có 3 trạng thái chính: Đã nối, Xe ở xa, Chưa ghép. Tạm ngắt và Đã ngắt thì giống Xe ở xa, chỉ còn số cũ, kèm nút Nối lại.
- Số của từng cell nằm trong thẻ Sức khỏe pin, bấm "Xem 23 cell" mới xổ ra, bấm lần nữa thì ẩn (Lin muốn vậy cho gọn, 26/12).
- Tab Pin: Sức khỏe pin nằm ngay dưới Đang sạc (Lin xin 26/12).
- Cài đặt là danh mục, bấm vào mục nào mới xem mục đó cho khỏi lướt (Lin xin 26/12, theo app EVBike). Hay dùng ở trên: SmartKey, Kết nối xe, Thông báo và cảnh báo, Hành trình và dữ liệu, Giọng đọc, Về app. Các mục giãn đều cho lấp hết trang, không để trống mảng dưới. SmartKey là phần tự bật khi gần, tự tắt khi xa, trước gọi là Tự động.
- Cài đặt có mục Kết nối xe (Lin xin 26/12, theo app EVBike). Chưa từng nối xe thật thì mục này là của xe demo:
  - Tạm ngắt: nhả xe cho máy khác nối, vì một lúc xe chỉ nối một điện thoại. Rời app rồi mở lại là tự nối.
  - Ngắt kết nối: không tự nối nữa, tới khi bấm Nối lại. Xe vẫn được nhớ.
  - Quên xe: có hỏi lại, xong thì xóa xe khỏi app. Ghép đôi trong Bluetooth của iPhone thì app không xóa được.
- Thứ chạy ngầm (đồng bộ giờ xe 1 lần/ngày, tiết kiệm pin) không ghi lên màn hình. Công tắc chỉ có tên, không chú thích.
- Ghim trạm phân biệt theo loại, nhìn là hiểu liền (Lin chốt 24/12): khách sạn (tím, cái giường), quán nước (xanh nước, ly có ống hút), quán ăn (cam, nĩa và dao), khác hoặc không rõ (xanh lá, tia sét, là icon mặc định). Nhiều trạm gần nhau thì gộp thành vòng tròn có số, viền tô theo loại bên trong. Đổi loại trong Sửa.
- Trạm có ghi chú thì hiện ghi chú trước, vì tên địa điểm trên Google Maps hay là chỗ gần đó. Riêng khách sạn hiện tên trước, vì ghi chú thường chỉ là giá phòng.
- Chi tiết chuyến: bản đồ có cờ đầu/cuối, km, tốc độ trung bình và nhanh nhất, thời gian, pin, ODO, lệch ODO so với GPS, ảnh, ghi chú, nút xóa.
- Lúc đang chỉ đường, băng xanh dương ở đầu màn hình: mũi tên, còn bao nhiêu mét, "Rẽ phải vào Lê Lợi", nút loa để tắt mở giọng đọc.
- Chỗ đỗ xe: nút xe máy cam trên bản đồ, bấm thì hiện "Xe đỗ ở đây", cách bao xa, đỗ lúc mấy giờ, nút "Đi tới xe". Đang ghi chuyến hay đang chỉ đường thì ẩn. Nút "Hú còi" có rồi nhưng mới là của xe demo.
- Cảnh báo tốc độ: 1 công tắc, chọn 40-80 km/h, rung và giọng nói.

## Xe demo (bản 1.6, 26/12)
- Lin xin xem giao diện thật của phần còn lại theo app mẫu, số lấy theo 1 xe demo. Số bịa nằm hết trong `App/Core/DemoBike.swift`; chỗ giữ trạng thái là `App/Bike/Bike.swift`. Nối được xe thật thì thay hai chỗ này.
- Chỉ là giao diện: tab Xe, tab Pin (trừ thẻ nhắc cân bằng cell), SmartKey trong Cài đặt, nút Hú còi, 1 chuyến mẫu có số ODO. Số demo không được đưa vào chỉ đường, ghi chuyến hay tính pin còn lại, vì mấy phần đó dùng để đi thật: % pin ở đó vẫn kéo tay.
- Lin thêm 26/12, lấy ý từ app EVBike:
  - Sạc tới mức nào thì báo: 50% cho lúc dừng giữa đường, 80% ở nhà, chọn được 50 tới 100%. Mới có giao diện, muốn báo thật phải đọc được % pin từ xe.
  - Nhắc sạc đầy theo kỳ để pin tự cân bằng cell. Phần này chạy thật bằng thông báo của iPhone, 19:00 đúng kỳ, không cần nối xe. Lin nhớ hãng dặn 3 tuần một lần, nhưng sách hướng dẫn ghi ít nhất mỗi tuần một lần, sạc tới 100% rồi cắm thêm tối thiểu 1 giờ: https://dat.bike/huong-dan-su-dung-xe-quantum/. App để sẵn 1 tuần, chọn được 1 tới 4 tuần.
  - Sức khỏe pin: dung lượng còn lại, số chu kỳ, độ lệch 23 cell. Mới có giao diện. Hãng lấy mốc 80% dung lượng là hết tuổi thọ thiết kế (cùng trang trên). Chưa có nguồn nói lệch bao nhiêu mV là xấu, nên app không chấm độ lệch.
- Lin thêm 26/12, xi nhan và thông báo (Lin nói làm giao diện demo trước là được):
  - Xi nhan của xe không kêu nên hay quên tắt. Xe đang xi nhan thì điện thoại kêu tích tắc và rung theo, mũi tên chớp ở tab Xe. Bản demo chỉ kêu lúc app đang mở. Làm thật thì phải kêu cả khi khóa máy trong túi, và phải thử trên iPhone thật xem app chạy nền có rung được không: chưa thấy nguồn chính thức nào nói rõ.
  - Tài liệu firmware 1.14 ghi xe có gửi xi nhan trái, phải trong khối số liệu đồng hồ (byte 12 và 13): https://github.com/hungphuong1984bn-tech/datbike/blob/main/docs/BLE_PROTOCOL_SPEC.md. Khối này phải đăng nhập được xe mới đọc ra, và chưa thử trên 1.15.
  - Xe vừa bật hoặc vừa tắt thì iPhone báo. Chỉ giữ một thông báo, cái mới đè cái cũ, mở app là tự dọn. Tài liệu 1.14 không ghi rõ byte nào là đang bật hay tắt.
- Giờ sạc tạm tính theo pin 72 V x 85 Ah và 10% hao lúc sạc (số 10% là giả định).

## Đọc xe thật theo DuBike (bản 1.7, 26/12)
- Lin dặn: chỉ dựa vào GitHub của DuBike, viết mới hoàn toàn, không lấy bản nối xe cũ (PR 7 ở repo cũ). Nguồn: https://github.com/ntlong25/db-ers, đọc ở commit b04a59d. Repo đó không có giấy phép, nên chỉ lấy mã các mục và cách xếp byte, code viết lại từ đầu.
- DuBike nối là đọc thẳng, không có bước đăng nhập. Xe 1.15 đòi đăng nhập thì cách này không đọc được, app sẽ ghi đúng như vậy ở từng mục.
- Các bước: tìm xe theo tên hoặc theo dịch vụ (15 giây), nối, xem dịch vụ, đăng ký nhận khối đồng hồ và khóa, mỗi giây hỏi mục pin, thông tin xe và mã lỗi một lần. App ẩn thì hỏi thưa hơn.
- Khác DuBike một chỗ: DuBike luôn ghi giờ lên xe trước khi đọc. App này đọc trước, không ra gì mới ghi giờ rồi đọc lại. Ngoài ra chỉ có nút Tìm xe là gửi lệnh cho xe.
- Tab Xe có nút "Nối xe thật". Nối rồi thì chỉ hiện số đọc được, mục nào thiếu để gạch, không trộn số demo. Dưới đó là từng bước, bước hỏng ghi lý do. Nút "Chép kết quả" chép hết ra để dán vào chat, đã giấu số khung và số máy.
- Số ra vô lý (pin 201%, điện áp 4.000 V) thì báo là gói lạ, không hiện như số thật.
- Chưa thử trên xe. Số thật chưa đưa vào chỉ đường và ghi chuyến, chờ Lin so với đồng hồ xe trước.
- Dung lượng pin: DuBike lấy mốc 48,5 Ah cho S1, trang của hãng ghi 85 Ah. Hai số lệch nhau, nên app chỉ hiện số Ah xe báo, không chấm phần trăm sức khỏe.

## Kỹ thuật
- Lin dùng Windows, không có máy Mac: build bằng máy macOS của GitHub Actions, tải file .ipa về rồi cài qua Sideloadly bằng một Apple ID phụ (loại thường, 7 ngày gia hạn một lần). Giữ nguyên một Apple ID.
- Bản đồ: MapLibre + OpenFreeMap + OpenStreetMap.
- Đường đi: valhalla1.openstreetmap.de, kiểu `motorcycle`. Thử 24/12: `motor_scooter` chỉ nhận dưới 200 km và hay đi vòng (Đà Lạt tới Nha Trang 175 km, `motorcycle` 135 km). `motorcycle` có lúc vào cao tốc (Hà Nội tới Hải Phòng), nên gặp cao tốc thì hỏi lại bằng `motor_scooter`.
- Báo rẽ: lấy các bước rẽ trong trả lời của Valhalla (`App/Core/Turn.swift`), câu chữ app tự viết. Mũi tên app tự vẽ để có vòng xoay. Qua chỗ rẽ 15 m mới chuyển sang chỗ kế. Đi lệch hơn 80 m trong 3 lần GPS liền thì hỏi đường mới, có gửi hướng đang chạy để không bị chỉ ngược chiều.
- Giọng đọc chỉ đường kiểu Google Maps, để nghe qua tai nghe (Lin chốt 24/12). Mỗi chỗ rẽ đọc hai lần: trước khoảng 25 giây chạy xe (200 tới 600 m) và trước khoảng 7 giây (45 tới 150 m), nên chạy càng nhanh đọc càng sớm (`App/Core/TurnCaller.swift`). Hai chỗ rẽ cách nhau dưới 150 m thì đọc luôn cả hai. Vài câu sắp tới được đoán và tạo tiếng trước.
- Giọng đọc là Quỳnh Như của [KorvaTTS](https://huggingface.co/dogenthq/KorvaTTS) (Lyn chọn 24/12), giấy phép Apache 2.0, chạy ngay trong iPhone bằng ONNX Runtime, không gửi câu nào lên mạng (`App/Voice`). Tải một lần 398 MB từ Hugging Face bằng nút trong Cài đặt, xóa được. Câu gấp mà tạo quá 1,2 giây, câu thường quá 4 giây, giọng chưa tải hoặc bị lỗi thì giọng có sẵn trong máy đọc thay. Giọng Siri thì Apple không cho app khác dùng: https://developer.apple.com/videos/play/wwdc2020/10022/
- iOS tắt app chạy nền nào dùng CPU nhiều quá (có máy đặt mức 60% trong 15 giây: https://developer.apple.com/forums/thread/758387), nên lúc khóa màn hình thì tạo xong một câu nghỉ gấp đôi rồi mới tạo câu kế. Nửa phút không cần thì trả lại bộ nhớ.
- Báo rẽ và nhắc tốc độ dùng chung một giọng (`App/Ride/Speaker.swift`), lúc nào cũng chỉ một câu: câu "rẽ ngay" được cắt ngang câu khác, nhắc tốc độ bị cắt thì nói lại sau. Nhạc nhỏ lại, podcast tạm dừng, nói xong trả lại. Đang có cuộc gọi thì không nói.
- Tìm địa chỉ: Nominatim (https://operations.osmfoundation.org/policies/nominatim/), chỉ hỏi khi bấm tìm vì họ cấm hỏi theo từng chữ gõ. Bản đồ theo đơn vị hành chính mới nên app tự bỏ "Quận 1", "Quận 9".
- Tầm pin: đầy 100% tính 200 km, dưới 25 km là sát pin. Số Lin chạy thật (24/12): quốc lộ 50-60 km/h khoảng 200 km, 40 km/h khoảng 250 km, trong phố hơn khoảng 10%. Lúc xem đường trước khi đi, app lấy mức thấp nhất cho khỏi kẹt giữa đường. Lúc đang chạy thì trừ dần theo tốc độ GPS (`App/Core/BatteryGauge.swift`), nối thẳng giữa các mốc: tới 30 km/h tính 275 km, 40 tính 250, 55 tính 200. Trên 60 km/h chưa có số chạy thật, app kéo dài đường tính và ghi "tạm tính". Chưa tính đèo dốc, gió, chở nặng.
- Nguồn ngoài về Quantum S1 (tra 24/12), lệch nhau nhiều:
  - Hãng ghi 285 km, không ghi tốc độ thử: https://dat.bike/xe-may-dien-quantum-s1/. Tinbanxe ghi 285 km là lý thuyết ở 35 km/h, thực tế 160-200 km: https://tinbanxe.vn/xe-may/datbike/quantum-s1/
  - VnReview, quốc lộ 50-60 km/h, gần 50 km: 1% pin đi 1,7 km: https://vnreview.vn/threads/trai-nghiem-xe-dien-dat-bike-quantum-s1-loi-giai-cho-bai-toan-kho-cua-xe-dien.52856
  - Đại lý chạy 245 km có đèo, pin 99% còn 6%: https://datbikexuancau.vn/dat-bike-quantum-s1-chinh-phuc-deo-da-trang-hanh-trinh-245km-khang-dinh-kha-nang-thay-the-xe-xang/
  - CafeF: riêng 15 km leo lên Tà Xùa hết 16% pin: https://cafef.vn/phuot-ta-xua-bang-chiec-xe-may-dien-nguoi-viet-san-xuat-duoc-quang-cao-mot-lan-sac-di-xa-nhat-viet-nam-188250110094212749.chn
- Nối xe (kế hoạch cũ, từ 26/12 làm theo DuBike, xem mục trên): dựa trên github My-Bike-Smartkey/d-smartkey-lite (MIT, tới firmware ~1.11). Repo hungphuong1984bn-tech/datbike (S1, firmware 1.14) không có giấy phép: chỉ đọc tài liệu giao thức, KHÔNG chép code.
- Trạm lưu ở file riêng trong máy (`App/Core`). Mỗi trạm có sẵn có `id` cố định trong `tram_sac.json`: không đổi, không dùng lại `id` cũ. Bản app mới chỉ thêm trạm mới và cập nhật trạm Lin chưa đụng; trạm đã sửa giữ nguyên, trạm đã xóa không quay lại. Các đợt sau lưu ra file khác.
- Chuyến đi: mỗi chuyến một file thông tin, một file đường đi ghi nối dần từng 10 m, và các file ảnh. App tắt giữa chừng thì lần mở sau chốt chuyến ở điểm cuối. File sao lưu có đủ chuyến và ảnh; nhập file thì chỉ thêm chuyến chưa có.
- Ghi chuyến và chỉ đường vẫn lấy GPS khi tắt màn hình (`UIBackgroundModes`: location, audio trong `DatBike-Info.plist`), chỉ trong lúc đang ghi hoặc đang chỉ đường.
- Chỗ đỗ xe tự lưu lúc kết thúc chuyến hoặc kết thúc chỉ đường (`App/Core/Parking.swift`): lấy chỗ đứng yên 15 giây đầu tiên sau lần cuối chạy trên 10 km/h, nên vào quán rồi mới bấm kết thúc vẫn đúng chỗ dựng xe. Xuống hầm mất GPS thì lấy chỗ cuối còn bắt được. "Đi tới xe" hỏi đường đi bộ cùng máy chủ Valhalla, không trừ pin, không đổi chỗ đỗ.
- Nền bản đồ là kiểu Dark của OpenFreeMap tô lại xanh rêu, tên tiếng Việt, bỏ đường yêu sách trên biển (`App/Resources/kieu_ban_do.json`).
- Apple Watch: không làm app riêng. Làm nút Bật/Tắt, Khóa cổ, Tìm xe cho Trung tâm điều khiển iPhone, watchOS 26 dùng lại được; lệnh chạy qua iPhone.

## Chưa chắc, phải thử
- Cài đè giữ được dữ liệu (đã thử 24/12). Chưa biết app hết hạn 7 ngày rồi gia hạn thì còn dữ liệu không: xuất file trước khi hết hạn.
- Xe đang ở firmware 1.15, chưa có tài liệu ghép đôi công khai. Ảnh nRF Connect Lin gửi 24/12 cho thấy xe bày ra các dịch vụ Bluetooth giống tài liệu 1.14, nên đọc % pin nhiều khả năng làm được, nhưng chưa thử.
- Ghép app khác thì xe có thể lưu mật khẩu mới, đổi qua lại phải quẹt thẻ lại (theo tài liệu 1.14).
- Lệnh sạc nhanh mới thấy ở dòng Era, có thể S1 không nhận. Không nhận thì bỏ.
- Nút Trung tâm điều khiển có chạy với Apple ID thường không.

## Còn chờ Lin
- Chốt giao diện mẫu.
- Đời Apple Watch và bản watchOS (chỉ cần trước đợt 4).
- Gửi thêm danh sách trạm sạc.
