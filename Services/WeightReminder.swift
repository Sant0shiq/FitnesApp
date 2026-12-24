import Foundation
import UserNotifications

/// Напоминание взвеситься раз в неделю (локальное уведомление, без сервера и без интернета).
/// По умолчанию — понедельник, 8:00. Настраивается в «Настройках».
enum WeightReminder {
    static let enabledKey = "weightReminderEnabled"
    static let weekdayKey = "weightReminderWeekday"
    static let hourKey = "weightReminderHour"
    static let minuteKey = "weightReminderMinute"
    static let askedKey = "weightReminderAsked"
    static let identifier = "weekly-weight-reminder"

    /// Понедельник в календаре Apple (1 — воскресенье).
    static let defaultWeekday = 2
    static let defaultHour = 8

    /// Дни недели с понедельника: (номер в календаре Apple, название).
    static let weekdays: [(value: Int, title: String)] = [
        (2, "Понедельник"), (3, "Вторник"), (4, "Среда"), (5, "Четверг"),
        (6, "Пятница"), (7, "Суббота"), (1, "Воскресенье")
    ]

    static func trigger(weekday: Int, hour: Int, minute: Int) -> UNCalendarNotificationTrigger {
        var components = DateComponents()
        components.weekday = weekday
        components.hour = hour
        components.minute = minute
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
    }

    static func content() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Время взвеситься"
        content.body = "Раз в неделю, утром натощак — так вес точнее. Открой FitLevel и запиши."
        content.sound = .default
        return content
    }

    /// Запрашивает разрешение (если нужно) и ставит еженедельное напоминание. false — уведомления запрещены.
    @discardableResult
    static func schedule(weekday: Int, hour: Int, minute: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content(),
            trigger: trigger(weekday: weekday, hour: hour, minute: minute)
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    /// Один раз после обновления: включает напоминание по умолчанию (понедельник, 8:00).
    /// Если пользователь запретит уведомления — напоминание остаётся выключенным.
    static func setUpOnceIfNeeded(defaults: UserDefaults = .standard) async {
        guard !defaults.bool(forKey: askedKey) else { return }
        defaults.set(true, forKey: askedKey)
        defaults.set(defaultWeekday, forKey: weekdayKey)
        defaults.set(defaultHour, forKey: hourKey)
        defaults.set(0, forKey: minuteKey)
        let scheduled = await schedule(weekday: defaultWeekday, hour: defaultHour, minute: 0)
        defaults.set(scheduled, forKey: enabledKey)
    }
}
