# datbike-s1

App iPhone tự dùng cho xe Dat Bike Quantum S1. Kế hoạch: [docs/PLAN.md](docs/PLAN.md).

**Repo này công khai.** Mọi thứ đẩy lên, cả log và file `.ipa` của mỗi lần build, ai cũng xem được. Đừng đưa vào đây mật khẩu, mã đăng nhập xe, số khung, chuyến đi thật, vị trí nhà, ảnh chụp từ máy thật. Trạm trong `docs/tram_sac.json` là chỗ sạc, công khai được; nhà riêng của người khác thì không đưa vào.

Phần lấy của người khác và giấy phép của họ: [THIRD_PARTY.md](THIRD_PARTY.md).

## Build và cài

1. Đẩy code app lên một nhánh, hoặc vào tab Actions, chọn **Build IPA**, bấm **Run workflow**.
2. Build xong thì tải file `.ipa` ở cuối trang của lần chạy đó (giữ 7 ngày).
3. Kéo file `.ipa` vào Sideloadly rồi cài bằng Apple ID phụ.

Luôn dùng cùng một Apple ID và giữ nguyên mã app `com.nthlyn.datbikes1`. Đổi một trong hai thì không cài đè lên bản cũ được.

Thêm `[bấm thử]` vào lời nhắn commit thì workflow chạy thêm `UITests`: bấm thử app trên iPhone giả lập và in ảnh từng bước vào log. Tốn thêm vài phút. Chạy lại vài bài thôi thì ghi tên bài: `[bấm thử testAGhiChuyen]`.

## Code

- `App/Core`: trạm, chuyến đi, quy tắc cập nhật, lưu file, sao lưu, đo đường, tính pin và chọn chỗ ghé sạc. Chạy thử không cần iPhone: `swiftc -D DEBUG -swift-version 6 App/Core/*.swift Tests/*.swift -o /tmp/thu && /tmp/thu docs/tram_sac.json`
- `App/Map`: bản đồ ([MapLibre](https://github.com/maplibre/maplibre-gl-native-distribution), nền từ [OpenFreeMap](https://openfreemap.org)), ghim, tìm trạm, thẻ trạm.
- `App/Directions`: chỉ đường, báo rẽ (đường đi từ [Valhalla của FOSSGIS](https://github.com/valhalla/valhalla#demo-server)), tìm địa chỉ ([Nominatim](https://operations.osmfoundation.org/policies/nominatim/)).
- `App/Ride`: GPS lúc đang chạy, trừ pin dần, nhắc quá tốc độ, giọng nói.
- `App/BikeLink`: nối xe thật và đọc số theo cách của [DuBike](https://github.com/ntlong25/db-ers). Cách nói chuyện với xe nằm trong `App/Core/DuBike.swift`, `BikeTelemetry.swift` và `BikeLink.swift`, thử được bằng xe giả (`FakeRadio.swift`). Chưa thử trên xe thật.
- `App/Bike`: tab Xe và tab Pin, lúc chưa nối xe thì đang chạy bằng số của xe demo (`App/Core/DemoBike.swift`). Riêng nhắc sạc cân bằng cell (`BalanceReminder.swift`) là chạy thật.
- `App/Voice`: giọng Quỳnh Như: tải về, tạo tiếng ngay trong máy, cất lại để dùng sau.
- `Vendor`: ONNX Runtime để chạy giọng đó. Chạy `Vendor/lay-onnxruntime.sh` một lần rồi mới mở Xcode hay build.
- `App/Trips`: ghi chuyến, danh sách, chi tiết, ảnh.
- `docs/tram_sac.json`: danh sách trạm có sẵn, đóng gói thẳng vào app. Thêm trạm thì thêm `id` mới, không đổi hay dùng lại `id` cũ.
