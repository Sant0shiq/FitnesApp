import Foundation
import UserNotifications

/// Уведомления «Системы»: срочные задания днём и штрафной подъём в 7:00.
/// Всё локально на телефоне, без сервера.
enum HunterAlerts {
    static let urgentPrefix = "hunter.urgent."
    static let wakeID = "hunter.penalty.wake"
    static let warningID = "hunter.penalty.warning"
    static let warningHour = 21
    /// На сколько дней вперёд ставятся срочные задания (iOS держит до 64 уведомлений).
    static let daysAhead = 3

    // MARK: - Что ставить (чистые функции для тестов)

    /// Срочные задания, которые ещё впереди: сегодня после `now` и следующие дни.
    static func upcomingUrgent(now: Date, window: ClosedRange<Int>, todayPaused: Bool,
                               calendar: Calendar = .current) -> [UrgentSlot] {
        let today = calendar.startOfDay(for: now)
        return (0..<daysAhead).flatMap { offset -> [UrgentSlot] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return [] }
            if offset == 0 && todayPaused { return [] }
            return HunterUrgent.slots(for: day, window: window, calendar: calendar).filter { $0.time > now }
        }
    }

    /// Нужен ли штрафной подъём завтра: квест сегодня не закрыт и щита нет.
    static func needsWake(profile: HunterProfile, systemEnabled: Bool, penaltyEnabled: Bool) -> Bool {
        systemEnabled && penaltyEnabled && !profile.todayPaused && !profile.todayCleared && profile.shields == 0
    }

    static func urgentContent(_ slot: UrgentSlot) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "⚡ Срочное задание: \(slot.task.title)"
        content.body = "\(slot.task.detail) Награда +\(slot.task.xp) опыта. Отметьте в «Системе»."
        content.sound = .default
        return content
    }

    static func wakeContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "ШТРАФ"
        content.body = "Вчерашний квест провален. Штрафное задание: " + HunterUrgent.penaltyTaskSteps.joined(separator: ", ") + "."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        return content
    }

    static func warningContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Квест дня не выполнен"
        content.body = "До полуночи ещё можно успеть. Иначе — штраф и подъём в 7:00 со штрафным заданием."
        content.sound = .default
        return content
    }

    // MARK: - Постановка

    private static func authorized(_ center: UNUserNotificationCenter) async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        switch status {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        default: return false
        }
    }

    /// Пересобрать все уведомления «Системы» под текущее состояние.
    static func sync(profile: HunterProfile, now: Date = .now, defaults: UserDefaults = .standard) async {
        let center = UNUserNotificationCenter.current()
        let systemOn = HunterSettings.isEnabled(defaults)
        let urgentOn = systemOn && HunterUrgent.isEnabled(defaults)
        let wake = needsWake(profile: profile, systemEnabled: systemOn,
                             penaltyEnabled: HunterUrgent.penaltyTaskEnabled(defaults))

        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let old = pending.filter { $0.hasPrefix(urgentPrefix) } + [wakeID, warningID]
        center.removePendingNotificationRequests(withIdentifiers: old)

        // Настоящий будильник (iOS 26+): ставится вместо уведомления о подъёме, если включён и разрешён.
        var alarmSet = false
        if wake, PenaltyAlarm.isEnabled(defaults), let wakeDate = HunterUrgent.nextWakeDate(after: now) {
            alarmSet = await PenaltyAlarm.schedule(at: wakeDate, defaults: defaults)
        } else {
            PenaltyAlarm.cancel(defaults: defaults)
        }

        guard urgentOn || wake, await authorized(center) else { return }

        if urgentOn {
            let slots = upcomingUrgent(now: now, window: HunterUrgent.window(defaults), todayPaused: profile.todayPaused)
            for slot in slots {
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: slot.time)
                let request = UNNotificationRequest(identifier: urgentPrefix + slot.id, content: urgentContent(slot),
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
                try? await center.add(request)
            }
        }

        if wake, let wakeDate = HunterUrgent.nextWakeDate(after: now) {
            if !alarmSet {
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: wakeDate)
                try? await center.add(UNNotificationRequest(identifier: wakeID, content: wakeContent(),
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
            if let warning = Calendar.current.date(bySettingHour: warningHour, minute: 0, second: 0, of: now), warning > now {
                let wParts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: warning)
                try? await center.add(UNNotificationRequest(identifier: warningID, content: warningContent(),
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: wParts, repeats: false)))
            }
        }
    }
}
