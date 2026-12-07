import Foundation
import UserNotifications

/// 到点提醒：每 20 秒检查一次，到时间的待办发系统通知，并让小猫变橙色。
final class Reminder: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Reminder()

    /// 有待办到点时调用。参数：系统通知是否可用
    var onFire: ((Bool) -> Void)?
    /// 用户点了通知
    var onOpen: (() -> Void)?

    private var timer: Timer?
    private var authorized = false

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async { self?.authorized = granted }
        }
        let t = Timer(timeInterval: 20, repeats: true) { [weak self] _ in self?.check() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.check() }
    }

    func check() {
        let store = Store.shared
        let now = Date()
        let due = store.allItems.filter { item in
            guard !item.done, !item.notified, let d = item.due else { return false }
            return d <= now
        }
        guard !due.isEmpty else { return }
        store.markNotified(due.map { $0.id })
        for item in due { post(item) }
        onFire?(authorized)
    }

    private func post(_ item: TodoItem) {
        let content = UNMutableNotificationContent()
        content.title = "喵～该做这件事啦 🐱"
        content.body = item.title.isEmpty ? "（未命名待办）" : item.title
        content.sound = .default
        let req = UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    // App 在前台时也显示横幅
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in self?.onOpen?() }
        completionHandler()
    }
}
