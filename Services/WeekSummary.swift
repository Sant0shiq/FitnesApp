import Foundation

/// Итоги одного дня недели для графика.
struct WeekDayStat: Identifiable, Equatable {
    let day: Date
    let kcal: Double
    let protein: Double
    let waterMl: Int
    let workouts: Int
    var hasFood: Bool { kcal > 0 }
    var id: Date { day }
}

/// Неделя (с понедельника): дни, средние и короткий разбор. Только чтение.
struct WeekSummary: Equatable {
    let weekStart: Date
    let days: [WeekDayStat]
    let goals: Goals
    /// Средний вес за неделю и за предыдущую (nil — не взвешивались).
    let averageWeight: Double?
    let previousAverageWeight: Double?

    static func == (lhs: WeekSummary, rhs: WeekSummary) -> Bool {
        lhs.weekStart == rhs.weekStart && lhs.days == rhs.days
            && lhs.averageWeight == rhs.averageWeight && lhs.previousAverageWeight == rhs.previousAverageWeight
    }

    /// Понедельник недели, в которую попадает дата.
    static func weekStart(for date: Date, calendar: Calendar = .current) -> Date {
        var calendar = calendar
        calendar.firstWeekday = 2
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    static func make(
        weekStart: Date,
        meals: [MealEntry],
        workouts: [Workout],
        water: [WaterEntry],
        weights: [WeightEntry],
        goals: Goals,
        calendar: Calendar = .current
    ) -> WeekSummary {
        let start = calendar.startOfDay(for: weekStart)
        let days: [WeekDayStat] = (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let dayMeals = meals.filter { $0.date >= day && $0.date < next }
            return WeekDayStat(
                day: day,
                kcal: dayMeals.reduce(0) { $0 + $1.kcal },
                protein: dayMeals.reduce(0) { $0 + $1.protein },
                waterMl: water.filter { $0.date >= day && $0.date < next }.reduce(0) { $0 + $1.milliliters },
                workouts: workouts.filter { $0.isFinished && $0.date >= day && $0.date < next }.count
            )
        }
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        let previousStart = calendar.date(byAdding: .day, value: -7, to: start) ?? start
        return WeekSummary(
            weekStart: start,
            days: days,
            goals: goals,
            averageWeight: average(weights.filter { $0.date >= start && $0.date < end }.map(\.weight)),
            previousAverageWeight: average(weights.filter { $0.date >= previousStart && $0.date < start }.map(\.weight))
        )
    }

    private static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    // MARK: - Сводка

    var foodDays: [WeekDayStat] { days.filter(\.hasFood) }

    var averageKcal: Double? {
        foodDays.isEmpty ? nil : foodDays.reduce(0) { $0 + $1.kcal } / Double(foodDays.count)
    }

    var averageProtein: Double? {
        foodDays.isEmpty ? nil : foodDays.reduce(0) { $0 + $1.protein } / Double(foodDays.count)
    }

    /// Дни, когда калории в пределах ±10% от цели.
    var daysOnTarget: Int {
        let goal = Double(goals.calories)
        guard goal > 0 else { return 0 }
        return foodDays.filter { abs($0.kcal - goal) <= goal * 0.1 }.count
    }

    var workouts: Int { days.reduce(0) { $0 + $1.workouts } }

    var waterGoalDays: Int { days.filter { $0.waterMl >= goals.waterMl && goals.waterMl > 0 }.count }

    /// «30 ноября — 6 декабря».
    var rangeTitle: String {
        let end = days.last?.day ?? weekStart
        let format = Date.FormatStyle.dateTime.day().month(.wide)
        return "\(weekStart.formatted(format)) — \(end.formatted(format))"
    }

    /// Разбор недели: короткие строки по записям, без AI.
    var report: [String] {
        var lines: [String] = []
        if let kcal = averageKcal {
            lines.append("Калории: в среднем \(Fmt.int(kcal)) из \(Fmt.int(goals.calories)) ккал, в норме \(ProgressStreak.daysText(daysOnTarget)) из \(foodDays.count).")
            if let best = foodDays.min(by: { abs($0.kcal - Double(goals.calories)) < abs($1.kcal - Double(goals.calories)) }) {
                lines.append("Ближе всего к норме — \(best.day.formatted(.dateTime.weekday(.wide))), \(Fmt.int(best.kcal)) ккал.")
            }
        } else {
            lines.append("Еда за неделю не записана.")
        }
        if let protein = averageProtein {
            lines.append("Белок: в среднем \(Fmt.int(protein)) из \(goals.protein) г в день.")
        }
        lines.append(workouts > 0 ? "Тренировок: \(workouts)." : "Тренировок на этой неделе не было.")
        if days.contains(where: { $0.waterMl > 0 }) {
            lines.append("Вода: цель выполнена \(ProgressStreak.daysText(waterGoalDays)) из 7.")
        }
        if let weight = averageWeight {
            if let previous = previousAverageWeight {
                lines.append("Вес: в среднем \(Fmt.kg(weight)), к прошлой неделе \(Fmt.signedKg(weight - previous)).")
            } else {
                lines.append("Вес: в среднем \(Fmt.kg(weight)).")
            }
        }
        return lines
    }
}
