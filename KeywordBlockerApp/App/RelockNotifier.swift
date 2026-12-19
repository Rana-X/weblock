import Foundation
#if SCREEN_TIME
import UserNotifications
#endif

/// Hooks for the "WebLock re-locked. Open to confirm." alert (Screen Time build).
/// Injected so tests can count calls without touching real notifications.
struct RelockNotice {
    var schedule: (TimeInterval) -> Void
    var cancel: () -> Void
    var requestPermission: () async -> Void

    static let none = RelockNotice(schedule: { _ in }, cancel: {}, requestPermission: {})
}

#if SCREEN_TIME
/// Local notification at the end of the 2-minute installs window. iOS can't run WebLock
/// at that moment, so installs stay allowed until the app next runs (launch, foreground,
/// background refresh). The alert asks the user to open it, which re-denies installs.
enum RelockNotifier {
    static let identifier = "com.ranax.weblock.relock"

    static let live = RelockNotice(
        schedule: { seconds in schedule(after: seconds) },
        cancel: { cancel() },
        requestPermission: { await requestPermission() }
    )

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func schedule(after seconds: TimeInterval) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = "WebLock re-locked."
        content.body = "Open to confirm."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
#endif
