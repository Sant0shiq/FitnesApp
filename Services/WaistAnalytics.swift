import Foundation

/// Замер талии за один день (если за день несколько записей — берётся последняя).
struct WaistPoint: Identifiable, Hashable {
    let day: Date
    let centimeters: Double
    var id: Date { day }
}

/// Расчёты по талии. Замеры обычно раз в неделю, поэтому изменение «за N дней»
/// сравнивает последний замер с замером, ближайшим к дате «N дней назад».
enum WaistAnalytics {
    private static var calendar: Calendar { Calendar.current }

    /// Записи по порядку: сначала по дате, при равной дате — по времени создания.
    static func sorted(_ entries: [WaistEntry]) -> [WaistEntry] {
        entries.sorted { a, b in
            if a.date != b.date { return a.date < b.date }
            return a.createdAt < b.createdAt
        }
    }

    /// Одна точка на день, от старых к новым.
    static func dailyPoints(from entries: [WaistEntry]) -> [WaistPoint] {
        var byDay: [Date: Double] = [:]
        // Идём по порядку, поэтому для каждого дня остаётся последняя запись.
        for entry in sorted(entries) {
            byDay[calendar.startOfDay(for: entry.date)] = entry.centimeters
        }
        return byDay
            .map { WaistPoint(day: $0.key, centimeters: $0.value) }
            .sorted { $0.day < $1.day }
    }

    /// Изменение относительно предыдущего замера. Нужно минимум два дня с замерами.
    static func changeFromPrevious(points: [WaistPoint]) -> Double? {
        guard points.count >= 2 else { return nil }
        return points[points.count - 1].centimeters - points[points.count - 2].centimeters
    }

    /// Допуск в днях при поиске «замера N дней назад»: 7 → 3, 30 → 7, 90 → 22.
    static func tolerance(forDays days: Int) -> Int {
        max(3, days / 4)
    }

    /// Изменение за N дней: последний замер минус замер, ближайший к дате «последний − N дней».
    /// Если ближайший замер дальше допуска — nil («Недостаточно данных»).
    static func change(overDays days: Int, points: [WaistPoint]) -> Double? {
        guard let last = points.last,
              let target = calendar.date(byAdding: .day, value: -days, to: last.day)
        else { return nil }
        let allowed = tolerance(forDays: days)

        var best: (point: WaistPoint, distance: Int)?
        for point in points.dropLast() {
            let distance = abs(daysBetween(point.day, target))
            guard distance <= allowed else { continue }
            // При равном расстоянии оставляем более ранний замер (он идёт первым).
            if let current = best, distance >= current.distance { continue }
            best = (point, distance)
        }
        guard let base = best?.point else { return nil }
        return last.centimeters - base.centimeters
    }

    /// Точки за период графика. Для «Всё» — все точки.
    static func points(_ points: [WaistPoint], in period: ChartPeriod, now: Date = .now) -> [WaistPoint] {
        guard let start = period.startDate(relativeTo: now) else { return points }
        return points.filter { $0.day >= start }
    }

    private static func daysBetween(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }
}
