import Foundation
import Observation
@preconcurrency import UserNotifications

/// Báo lên màn hình khóa khi xe vừa bật hoặc vừa tắt, xe demo hay xe thật đều dùng.
/// Chỉ giữ một thông báo, cái mới đè cái cũ, mở app là tự dọn.
@MainActor
@Observable
final class PowerNotice {
    private(set) var isOn = UserDefaults.standard.bool(forKey: "bao-bat-tat")

    @ObservationIgnored var say: (Toast) -> Void = { _ in }

    private static let identifier = "xe-bat-tat"

    func turn(on: Bool) async {
        isOn = on
        if on, !(await Notifications.allow()) {
            isOn = false
            say(Notifications.refused)
        }
        UserDefaults.standard.set(isOn, forKey: "bao-bat-tat")
    }

    func report(isBikeOn: Bool, from name: String) {
        guard isOn else { return }
        let content = UNMutableNotificationContent()
        content.title = isBikeOn ? "Xe vừa bật" : "Xe vừa tắt"
        content.body = name
        content.sound = .default
        Notifications.center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
    }

    func clear() {
        Notifications.center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }
}

/// Phần chung của các thông báo.
@MainActor
enum Notifications {
    static var center: UNUserNotificationCenter { .current() }
    static let refused = Toast(text: "Mở Cài đặt của iPhone, cho Dat Bike S1 gửi thông báo")

    private static let presenter = NotificationPresenter()

    /// Gọi một lần lúc mở app.
    static func start() {
        center.delegate = presenter
    }

    /// Lần đầu thì iPhone hỏi, các lần sau trả lời ngay.
    static func allow() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) == true
    }
}

/// Không có cái này thì app đang mở là iPhone không hiện thông báo của app.
private final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
