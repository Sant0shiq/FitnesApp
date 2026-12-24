import Foundation
import UserNotifications

/// Что делать при нажатии на уведомление.
/// Срочные задания и штрафной подъём открывают экран «Система».
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    static let openSystemKey = "route.openSystem"

    static func opensSystem(_ identifier: String) -> Bool {
        identifier.hasPrefix(HunterAlerts.urgentPrefix)
            || identifier == HunterAlerts.wakeID
            || identifier == HunterAlerts.warningID
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if Self.opensSystem(response.notification.request.identifier) {
            DispatchQueue.main.async {
                UserDefaults.standard.set(true, forKey: Self.openSystemKey)
            }
        }
        completionHandler()
    }

    /// Уведомление приходит, когда приложение открыто: показываем его баннером, а не молча.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}
