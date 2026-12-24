import Foundation

/// Срочное задание «Системы»: короткое дело, которое можно сделать на работе или дома.
struct UrgentTask: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let xp: Int
}

/// Срочное задание на конкретный день и время.
struct UrgentSlot: Identifiable, Equatable {
    var id: String { "\(day.timeIntervalSinceReferenceDate)-\(task.id)" }
    let day: Date
    let time: Date
    let task: UrgentTask
}

/// Случайные срочные задания в течение дня и штрафное задание после штрафа.
/// Всё хранится в UserDefaults: база не меняется.
enum HunterUrgent {
    static let enabledKey = "hunter.urgent.enabled"
    static let startHourKey = "hunter.urgent.startHour"
    static let endHourKey = "hunter.urgent.endHour"
    static let doneKey = "hunter.urgent.done"
    static let penaltyEnabledKey = "hunter.penaltyTask.enabled"
    static let penaltyDoneKey = "hunter.penaltyTask.done"

    static let perDay = 3
    static let minGapMinutes = 90
    /// Штраф, если штрафное задание не выполнено до конца дня.
    static let penaltyTaskMissXP = 50
    static let wakeHour = 7

    static let catalog: [UrgentTask] = [
        UrgentTask(id: "pushups30", title: "30 отжиманий", detail: "Можно в 2–3 подхода. От стола или стены — тоже засчитывается.", xp: 20),
        UrgentTask(id: "squats40", title: "40 приседаний", detail: "Спина прямая, пятки на полу.", xp: 20),
        UrgentTask(id: "plank60", title: "Планка 1 минута", detail: "На локтях. Можно 2 по 30 секунд.", xp: 20),
        UrgentTask(id: "walk10", title: "10 минут пешком", detail: "Лестница, улица или коридор — без телефона в руке.", xp: 15),
        UrgentTask(id: "water500", title: "Выпить 500 мл воды", detail: "Отметьте воду в дневнике.", xp: 10),
        UrgentTask(id: "neck", title: "Растяжка шеи и плеч", detail: "По 30 секунд наклоны в стороны, круги плечами назад.", xp: 10),
        UrgentTask(id: "stairs", title: "3 этажа по лестнице", detail: "Вверх пешком, в своём темпе.", xp: 15),
        UrgentTask(id: "calf50", title: "50 подъёмов на носки", detail: "Можно у стола, держась рукой.", xp: 15),
        UrgentTask(id: "lunges20", title: "20 выпадов", detail: "По 10 на ногу.", xp: 20),
        UrgentTask(id: "wallsit45", title: "Стульчик у стены 45 секунд", detail: "Колени под углом 90°.", xp: 20),
        UrgentTask(id: "posture", title: "2 минуты осанки", detail: "Сведите лопатки, подбородок назад, глубоко дышите.", xp: 10),
        UrgentTask(id: "dips15", title: "15 отжиманий от стула", detail: "Обратные отжимания, стул устойчивый.", xp: 20),
    ]

    // MARK: - Настройки

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) == nil ? true : defaults.bool(forKey: enabledKey)
    }

    static func window(_ defaults: UserDefaults = .standard) -> ClosedRange<Int> {
        let start = defaults.object(forKey: startHourKey) as? Int ?? 10
        let end = defaults.object(forKey: endHourKey) as? Int ?? 19
        let safeStart = min(max(start, 6), 21)
        return safeStart...max(safeStart + 2, min(end, 23))
    }

    static func setWindow(start: Int, end: Int, _ defaults: UserDefaults = .standard) {
        defaults.set(start, forKey: startHourKey)
        defaults.set(end, forKey: endHourKey)
    }

    static func penaltyTaskEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: penaltyEnabledKey) == nil ? true : defaults.bool(forKey: penaltyEnabledKey)
    }

    // MARK: - Расписание

    /// Детерминированный генератор: одно и то же расписание для дня при каждом запуске.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Задания дня: случайные, но одни и те же для этого дня, в окне часов, не чаще чем раз в 90 минут.
    static func slots(for day: Date, window: ClosedRange<Int>, calendar: Calendar = .current) -> [UrgentSlot] {
        let start = calendar.startOfDay(for: day)
        let parts = calendar.dateComponents([.year, .month, .day], from: start)
        let year: Int = parts.year ?? 0
        let month: Int = parts.month ?? 0
        let dayOfMonth: Int = parts.day ?? 0
        let seed = UInt64(year * 10_000 + month * 100 + dayOfMonth)
        var rng = SeededGenerator(state: seed &* 2_654_435_761)

        let first = window.lowerBound * 60
        let last = window.upperBound * 60
        let span = last - first
        let count = min(perDay, max(1, span / minGapMinutes))
        // Окно делится на равные части, в каждой — случайная минута с отступами, чтобы между заданиями был промежуток.
        let part = span / count
        var minutes: [Int] = []
        for index in 0..<count {
            let low = first + index * part
            let slack = max(0, part - minGapMinutes)
            minutes.append(low + (slack > 0 ? Int.random(in: 0...slack, using: &rng) : 0))
        }
        let tasks = catalog.shuffled(using: &rng).prefix(count)
        return zip(minutes, tasks).compactMap { minute, task in
            calendar.date(byAdding: .minute, value: minute, to: start).map { UrgentSlot(day: start, time: $0, task: task) }
        }
    }

    // MARK: - Выполнение

    static func doneIDs(_ defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: doneKey) ?? [])
    }

    static func isDone(_ slot: UrgentSlot, _ defaults: UserDefaults = .standard) -> Bool {
        doneIDs(defaults).contains(slot.id)
    }

    /// Отметить можно только задание, время которого уже пришло, и только сегодня.
    static func markDone(_ slot: UrgentSlot, now: Date = .now, _ defaults: UserDefaults = .standard,
                         calendar: Calendar = .current) -> Bool {
        guard slot.time <= now, calendar.isDate(slot.day, inSameDayAs: now) else { return false }
        var ids = doneIDs(defaults)
        ids.insert(slot.id)
        defaults.set(ids.sorted(), forKey: doneKey)
        return true
    }

    /// Опыт за выполненные срочные задания по дням (для расчёта «Системы»).
    static func xpByDay(from firstDay: Date, to today: Date, window: ClosedRange<Int>, done: Set<String>,
                        calendar: Calendar = .current) -> [Date: Int] {
        guard !done.isEmpty else { return [:] }
        var result: [Date: Int] = [:]
        var day = calendar.startOfDay(for: firstDay)
        let end = calendar.startOfDay(for: today)
        while day <= end {
            let xp = slots(for: day, window: window, calendar: calendar)
                .filter { done.contains($0.id) }
                .reduce(0) { $0 + $1.task.xp }
            if xp > 0 { result[day] = xp }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    // MARK: - Штрафное задание

    static let penaltyTaskTitle = "Штрафное задание"
    static let penaltyTaskSteps = [
        "Подъём в 7:00",
        "Йога «Утренняя» (около 10 минут)",
        "20 приседаний и 10 отжиманий",
    ]

    static func penaltyDoneDays(_ defaults: UserDefaults = .standard) -> Set<Date> {
        let list = defaults.array(forKey: penaltyDoneKey) as? [Double] ?? []
        return Set(list.map { Date(timeIntervalSinceReferenceDate: $0) })
    }

    static func markPenaltyTaskDone(now: Date = .now, _ defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        var days = penaltyDoneDays(defaults)
        days.insert(calendar.startOfDay(for: now))
        defaults.set(days.map(\.timeIntervalSinceReferenceDate).sorted(), forKey: penaltyDoneKey)
    }

    /// Когда звонить штрафному будильнику: 7:00 следующего дня.
    static func nextWakeDate(after now: Date, calendar: Calendar = .current) -> Date? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        return calendar.date(bySettingHour: wakeHour, minute: 0, second: 0, of: tomorrow)
    }
}
