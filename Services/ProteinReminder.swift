import Foundation
import SwiftData
import UserNotifications

/// Вечернее напоминание добрать белок. По желанию, по умолчанию выключено.
///
/// Локальное уведомление не может само посмотреть дневник в момент показа, поэтому план
/// пересчитывается, когда приложение запускается или уходит с экрана: если белок за сегодня
/// уже добран, сегодняшнее напоминание снимается. На следующие дни ставится общее
/// «проверь белок» — оно сработает, только если приложение в тот день не открывали.
enum ProteinReminder {
    static let enabledKey = "reminder.protein.enabled"
    static let hourKey = "reminder.protein.hour"
    static let defaultHour = 20
    static let prefix = "protein-reminder-"
    /// Меньше этого остатка — не беспокоим.
    static let minimumGap = 20.0
    static let daysAhead = 7

    struct Planned: Equatable {
        let identifier: String
        let date: Date
        let body: String
    }

    static func plan(eatenProtein: Double, goal: Int, now: Date, hour: Int,
                     calendar: Calendar = .current) -> [Planned] {
        guard goal > 0, (0...23).contains(hour) else { return [] }
        let today = calendar.startOfDay(for: now)
        var result: [Planned] = []
        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                  fire > now else { continue }
            if offset == 0 {
                let left = Double(goal) - eatenProtein
                guard left >= minimumGap else { continue }
                result.append(Planned(identifier: prefix + "0", date: fire,
                                      body: "Осталось добрать \(Int(left.rounded())) г белка из \(goal). \(idea(for: left))"))
            } else {
                result.append(Planned(identifier: prefix + String(offset), date: fire,
                                      body: "Проверь белок за день: цель \(goal) г. Если не добрал — творог, яйца или протеин."))
            }
        }
        return result
    }

    /// Простая подсказка, чем добрать.
    static func idea(for grams: Double) -> String {
        switch grams {
        case ..<35: return "Хватит пачки творога (≈ 30 г) или порции протеина."
        case ..<70: return "Например, куриная грудка 200 г (≈ 46 г) и стакан кефира."
        default: return "Большой остаток: плотный ужин с мясом или рыбой и порция протеина."
        }
    }

    static func content(_ body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Белок за день"
        content.body = body
        content.sound = .default
        return content
    }

    static func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Разрешение на уведомления. false — запрещены.
    static func authorize() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Пересчитывает напоминания по сегодняшнему дневнику. Если выключено — снимает их.
    @MainActor
    static func refresh(in context: ModelContext, now: Date = .now, defaults: UserDefaults = .standard) async {
        guard defaults.bool(forKey: enabledKey) else {
            await cancelAll()
            return
        }
        let hour = defaults.object(forKey: hourKey) as? Int ?? defaultHour
        let start = DayRange.start(of: now)
        let end = DayRange.nextDayStart(after: now)
        let meals = (try? context.fetch(FetchDescriptor<MealEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))) ?? []
        let settings = try? context.fetch(FetchDescriptor<UserSettings>()).first
        let goal = Goals(settings: settings).protein
        let eaten = meals.reduce(0) { $0 + $1.protein }

        await cancelAll()
        let center = UNUserNotificationCenter.current()
        for item in plan(eatenProtein: eaten, goal: goal, now: now, hour: hour) {
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.date)
            let request = UNNotificationRequest(identifier: item.identifier, content: content(item.body),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }
}
