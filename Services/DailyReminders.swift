import Foundation
import UserNotifications

/// Ежедневные напоминания: пить воду в течение дня и записать еду вечером.
/// Локальные уведомления, без сервера и интернета. По умолчанию выключены, включаются в «Настройках».
enum DailyReminders {
    // Вода
    static let waterEnabledKey = "reminder.water.enabled"
    static let waterStartKey = "reminder.water.start"
    static let waterEndKey = "reminder.water.end"
    static let waterEveryKey = "reminder.water.every"
    static let defaultWaterStart = 9
    static let defaultWaterEnd = 21
    static let defaultWaterEvery = 2
    static let waterIntervals = [1, 2, 3, 4]
    static let waterPrefix = "water-reminder-"

    // Дневник еды
    static let diaryEnabledKey = "reminder.diary.enabled"
    static let diaryHourKey = "reminder.diary.hour"
    static let diaryMinuteKey = "reminder.diary.minute"
    static let defaultDiaryHour = 21
    static let diaryIdentifier = "diary-reminder"

    /// Часы напоминаний о воде: от start до end включительно с шагом every.
    /// 9…21 каждые 2 ч → 9, 11, 13, 15, 17, 19, 21. Неверные значения дают пустой список.
    static func waterHours(start: Int, end: Int, every: Int) -> [Int] {
        guard (0...23).contains(start), (0...23).contains(end), start <= end, every >= 1 else { return [] }
        return Array(stride(from: start, through: end, by: every))
    }

    static func dailyTrigger(hour: Int, minute: Int) -> UNCalendarNotificationTrigger {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
    }

    static func waterContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Стакан воды"
        content.body = "Выпейте воды и отметьте в FitLevel: «+» на главной или «Добавь воду в FitLevel»."
        content.sound = .default
        return content
    }

    static func diaryContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Записать еду за день"
        content.body = "Если что-то не записали, добавьте сейчас — так итог дня будет точным."
        content.sound = .default
        return content
    }

    private static func authorize() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Ставит напоминания о воде заново. false — уведомления запрещены.
    @discardableResult
    static func scheduleWater(start: Int, end: Int, every: Int) async -> Bool {
        guard await authorize() else { return false }
        await cancelWater()
        let center = UNUserNotificationCenter.current()
        for hour in waterHours(start: start, end: end, every: every) {
            let request = UNNotificationRequest(
                identifier: waterPrefix + String(hour),
                content: waterContent(),
                trigger: dailyTrigger(hour: hour, minute: 0)
            )
            try? await center.add(request)
        }
        return true
    }

    static func cancelWater() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(waterPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    @discardableResult
    static func scheduleDiary(hour: Int, minute: Int) async -> Bool {
        guard await authorize() else { return false }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [diaryIdentifier])
        let request = UNNotificationRequest(identifier: diaryIdentifier, content: diaryContent(), trigger: dailyTrigger(hour: hour, minute: minute))
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancelDiary() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [diaryIdentifier])
    }
}
