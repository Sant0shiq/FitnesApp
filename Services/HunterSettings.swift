import Foundation

/// Настройки «Системы». Хранятся в UserDefaults (настройка устройства, база не меняется).
/// Пауза и дни тренировок не попадают в резервную копию базы: после восстановления
/// на новом телефоне режим начнётся заново с дня восстановления, без старых штрафов.
enum HunterSettings {
    static let enabledKey = "hunter.enabled"
    static let startKey = "hunter.startDate"
    static let weekdaysKey = "hunter.trainingWeekdays"
    static let pausedKey = "hunter.pausedDays"
    static let disabledAtKey = "hunter.disabledAt"

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) == nil ? true : defaults.bool(forKey: enabledKey)
    }

    /// Выключение ставит паузу на все дни до повторного включения, чтобы за них не было штрафов
    /// и чтобы выключение не стирало уже полученные штрафы.
    static func setEnabled(_ enabled: Bool, now: Date = .now, _ defaults: UserDefaults = .standard,
                           calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        if enabled {
            if let disabledAt = defaults.object(forKey: disabledAtKey) as? Double {
                var day = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: disabledAt))
                var paused = pausedDays(defaults)
                while day < today {
                    paused.insert(day)
                    guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    day = next
                }
                savePaused(paused, defaults)
                defaults.removeObject(forKey: disabledAtKey)
            }
        } else if isEnabled(defaults) {
            defaults.set(today.timeIntervalSinceReferenceDate, forKey: disabledAtKey)
        }
        defaults.set(enabled, forKey: enabledKey)
    }

    /// Начало режима: первый запуск «Системы». До этого дня штрафов нет.
    static func startDate(now: Date = .now, _ defaults: UserDefaults = .standard) -> Date {
        if let value = defaults.object(forKey: startKey) as? Double {
            return Date(timeIntervalSinceReferenceDate: value)
        }
        let start = Calendar.current.startOfDay(for: now)
        defaults.set(start.timeIntervalSinceReferenceDate, forKey: startKey)
        return start
    }

    static func trainingWeekdays(_ defaults: UserDefaults = .standard) -> Set<Int> {
        guard let list = defaults.array(forKey: weekdaysKey) as? [Int] else { return [2, 4, 6] }
        return Set(list.filter { (1...7).contains($0) })
    }

    static func setTrainingWeekdays(_ days: Set<Int>, _ defaults: UserDefaults = .standard) {
        defaults.set(days.sorted(), forKey: weekdaysKey)
    }

    static func pausedDays(_ defaults: UserDefaults = .standard) -> Set<Date> {
        let list = defaults.array(forKey: pausedKey) as? [Double] ?? []
        return Set(list.map { Date(timeIntervalSinceReferenceDate: $0) })
    }

    /// Пауза ставится только на сегодня: прошедший день задним числом не спасти.
    static func setPausedToday(_ paused: Bool, now: Date = .now, _ defaults: UserDefaults = .standard,
                               calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        var days = pausedDays(defaults)
        if paused { days.insert(today) } else { days.remove(today) }
        savePaused(days, defaults)
    }

    private static func savePaused(_ days: Set<Date>, _ defaults: UserDefaults) {
        defaults.set(days.map(\.timeIntervalSinceReferenceDate).sorted(), forKey: pausedKey)
    }

    static func config(goals: Goals, now: Date = .now, _ defaults: UserDefaults = .standard) -> HunterConfig {
        HunterConfig(
            startDate: startDate(now: now, defaults),
            trainingWeekdays: trainingWeekdays(defaults),
            pausedDays: pausedDays(defaults),
            waterGoalMl: goals.waterMl,
            proteinGoal: goals.protein,
            stepsGoal: goals.stepsMin,
            urgentXP: HunterUrgent.xpByDay(from: startDate(now: now, defaults), to: now,
                                           window: HunterUrgent.window(defaults), done: HunterUrgent.doneIDs(defaults)),
            penaltyTasks: HunterUrgent.penaltyTaskEnabled(defaults),
            penaltyTasksDone: HunterUrgent.penaltyDoneDays(defaults)
        )
    }
}
