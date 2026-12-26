import Foundation
import Observation
@preconcurrency import UserNotifications

/// Nhắc sạc đầy theo kỳ để pin cân bằng cell.
/// Phần này chạy thật: chỉ tính theo ngày nên không cần nối xe.
@MainActor
@Observable
final class BalanceReminder {
    private(set) var isOn = UserDefaults.standard.bool(forKey: "nhac-can-bang")
    private(set) var plan: BalancePlan

    @ObservationIgnored var say: (Toast) -> Void = { _ in }

    /// Đặt sẵn vài kỳ, để lâu không mở app vẫn được nhắc.
    private static let identifiers = (0..<8).map { "can-bang-\($0)" }

    init() {
        let weeks = UserDefaults.standard.integer(forKey: "chu-ky-can-bang")
        let last = UserDefaults.standard.object(forKey: "lan-can-bang") as? Date
        plan = BalancePlan(
            weeks: BalancePlan.choices.contains(weeks) ? weeks : BalancePlan.usualWeeks, last: last ?? .now)
        if isOn { schedule() }
    }

    /// Lần đầu bật thì iPhone hỏi quyền gửi thông báo.
    func turn(on: Bool) async {
        guard on else {
            isOn = false
            return save()
        }
        isOn = true
        guard await Notifications.allow() else {
            isOn = false
            return say(Notifications.refused)
        }
        plan.last = .now
        save()
    }

    func setWeeks(_ weeks: Int) {
        plan.weeks = weeks
        save()
    }

    /// Vừa sạc đầy xong: kỳ sau tính lại từ hôm nay.
    func charged() {
        let before = plan
        Notifications.center.removeDeliveredNotifications(withIdentifiers: Self.identifiers)
        plan.last = .now
        save()
        say(Toast(text: "Kỳ sau: \(Wording.day(plan.due()))", actionTitle: "Hoàn tác") { [weak self] in
            self?.plan = before
            self?.save()
        })
    }

    private func save() {
        UserDefaults.standard.set(isOn, forKey: "nhac-can-bang")
        UserDefaults.standard.set(plan.weeks, forKey: "chu-ky-can-bang")
        UserDefaults.standard.set(plan.last, forKey: "lan-can-bang")
        schedule()
    }

    private func schedule() {
        let center = Notifications.center
        center.removePendingNotificationRequests(withIdentifiers: Self.identifiers)
        guard isOn else { return }
        var dates = plan.alerts(after: .now, count: Self.identifiers.count)
        // Bấm thử không chờ cả tuần được, nên cho kỳ đầu tới sau vài giây.
        let soon = UserDefaults.standard.double(forKey: "thu-nhac-sau")
        if soon > 0 { dates[0] = .now.addingTimeInterval(soon) }
        for (identifier, date) in zip(Self.identifiers, dates) {
            let content = UNMutableNotificationContent()
            content.title = "Tới kỳ sạc cân bằng pin"
            content.body = "Sạc tới 100% rồi để cắm thêm ít nhất 1 giờ. Xong thì vào tab Pin bấm Vừa sạc xong."
            content.sound = .default
            let time = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            center.add(UNNotificationRequest(
                identifier: identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: false)))
        }
    }
}
