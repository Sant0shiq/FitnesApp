import Foundation

/// Работа с днями: начало дня, переход на соседний день, подписи «Сегодня / Вчера».
enum DayRange {
    private static var calendar: Calendar { Calendar.current }

    /// 00:00 указанного дня.
    static func start(of date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// 00:00 следующего дня.
    static func nextDayStart(after date: Date) -> Date {
        let dayStart = start(of: date)
        return calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
    }

    /// День, сдвинутый на N дней (−1 — вчера, +1 — завтра).
    static func shift(_ date: Date, byDays days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: start(of: date)) ?? date
    }

    static func isToday(_ date: Date) -> Bool {
        calendar.isDateInToday(date)
    }

    /// Дата для новой записи в выбранный день.
    /// Если это сегодня — текущий момент. Если прошлый день — тот день, но с текущим временем суток.
    static func entryDate(for day: Date, now: Date = .now) -> Date {
        if calendar.isDate(day, inSameDayAs: now) { return now }
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        return calendar.date(
            bySettingHour: parts.hour ?? 12,
            minute: parts.minute ?? 0,
            second: 0,
            of: day
        ) ?? day
    }

    /// «Сегодня», «Вчера» или день недели с большой буквы.
    static func title(for day: Date) -> String {
        if calendar.isDateInToday(day) { return "Сегодня" }
        if calendar.isDateInYesterday(day) { return "Вчера" }
        return day.formatted(.dateTime.weekday(.wide)).capitalized
    }
}
