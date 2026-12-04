import Foundation

/// Серия дней с записями в дневнике. Только чтение: считает по уже сохранённым данным.
///
/// День считается «активным», если в нём есть хоть одна запись: еда, завершённая тренировка,
/// взвешивание или вода. Серия не обрывается, пока сегодняшний день ещё не заполнен:
/// если вчера была запись, а сегодня пока нет — серия продолжается со вчерашнего дня.
enum ProgressStreak {
    /// Начала активных дней (00:00).
    static func activeDays(_ dates: [Date], calendar: Calendar = .current) -> Set<Date> {
        Set(dates.map { calendar.startOfDay(for: $0) })
    }

    /// Текущая серия: сколько дней подряд с записями, заканчивая сегодня (или вчера, если сегодня пусто).
    static func current(days: Set<Date>, today: Date = .now, calendar: Calendar = .current) -> Int {
        let todayStart = calendar.startOfDay(for: today)
        var day = todayStart
        if !days.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart),
                  days.contains(yesterday) else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    /// Самая длинная серия за всё время.
    static func best(days: Set<Date>, calendar: Calendar = .current) -> Int {
        var best = 0
        var run = 0
        var previous: Date?
        for day in days.sorted() {
            if let previous, let next = calendar.date(byAdding: .day, value: 1, to: previous),
               calendar.isDate(next, inSameDayAs: day) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// Активных дней за последние `lastDays` дней, включая сегодня.
    static func count(days: Set<Date>, lastDays: Int, today: Date = .now, calendar: Calendar = .current) -> Int {
        let todayStart = calendar.startOfDay(for: today)
        guard let start = calendar.date(byAdding: .day, value: -(lastDays - 1), to: todayStart) else { return 0 }
        return days.filter { $0 >= start && $0 <= todayStart }.count
    }

    /// Ячейки календаря месяца: недели по 7 дней, с понедельника. nil — пустая клетка до 1-го или после конца месяца.
    static func monthGrid(containing date: Date, calendar: Calendar = .current) -> [[Date?]] {
        var calendar = calendar
        calendar.firstWeekday = 2
        guard let month = calendar.dateInterval(of: .month, for: date),
              let dayCount = calendar.range(of: .day, in: .month, for: date)?.count
        else { return [] }
        let firstWeekday = calendar.component(.weekday, from: month.start)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<dayCount {
            cells.append(calendar.date(byAdding: .day, value: offset, to: month.start))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<($0 + 7)]) }
    }

    /// «1 день», «3 дня», «5 дней».
    static func daysText(_ count: Int) -> String {
        let mod10 = count % 10
        let mod100 = count % 100
        let word: String
        if mod10 == 1 && mod100 != 11 {
            word = "день"
        } else if (2...4).contains(mod10) && !(12...14).contains(mod100) {
            word = "дня"
        } else {
            word = "дней"
        }
        return "\(count) \(word)"
    }
}
