import Foundation

/// Тренировки за период.
struct WorkoutPeriodStats: Equatable {
    let workouts: Int
    let sets: Int
    /// Сумма «вес × повторения» по выполненным подходам, кг.
    let volume: Double
    /// Тренировок в неделю в среднем за период.
    let perWeek: Double
}

/// Объём тренировок за одну неделю (для графика).
struct WeekVolume: Identifiable, Equatable {
    /// Начало недели.
    let weekStart: Date
    let workouts: Int
    let volume: Double
    var id: Date { weekStart }
}

/// Питание за период: средние значения по дням, когда были записи.
struct NutritionPeriodStats: Equatable {
    let daysLogged: Int
    let averageKcal: Double
    let averageProtein: Double
}

/// Сводка для вкладки «Прогресс». Только чтение: считает по уже сохранённым данным.
enum ProgressSummary {
    private static var calendar: Calendar { Calendar.current }

    /// Периоды, которые предлагает вкладка.
    static let periods: [ChartPeriod] = [.week, .month, .quarter]

    /// Начало периода (00:00 первого дня) для периода из `periods`.
    static func start(of period: ChartPeriod, now: Date = .now) -> Date {
        period.startDate(relativeTo: now) ?? DayRange.start(of: now)
    }

    /// Завершённые тренировки, начатые не раньше `start`.
    static func workoutStats(_ workouts: [Workout], since start: Date, days: Int) -> WorkoutPeriodStats {
        let inPeriod = finished(workouts, since: start)
        let sets = inPeriod.reduce(0) { $0 + $1.completedSetsCount }
        let totalVolume = inPeriod.reduce(0.0) { $0 + ProgressSummary.volume(of: $1) }
        let weeks = max(Double(days) / 7, 1)
        return WorkoutPeriodStats(
            workouts: inPeriod.count,
            sets: sets,
            volume: totalVolume,
            perWeek: Double(inPeriod.count) / weeks
        )
    }

    /// Объём по неделям, от старых к новым. Пустые недели внутри периода тоже показываются.
    static func weeklyVolume(_ workouts: [Workout], since start: Date, now: Date = .now) -> [WeekVolume] {
        guard let firstWeek = calendar.dateInterval(of: .weekOfYear, for: start)?.start,
              let lastWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start
        else { return [] }

        var totals: [Date: (workouts: Int, volume: Double)] = [:]
        for workout in finished(workouts, since: start) {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: workout.date)?.start else { continue }
            let current = totals[week] ?? (0, 0)
            totals[week] = (current.workouts + 1, current.volume + ProgressSummary.volume(of: workout))
        }

        var result: [WeekVolume] = []
        var week = firstWeek
        while week <= lastWeek {
            let value = totals[week] ?? (0, 0)
            result.append(WeekVolume(weekStart: week, workouts: value.workouts, volume: value.volume))
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: week) else { break }
            week = next
        }
        return result
    }

    /// Средние калории и белок за дни с записями, начиная с `start`.
    /// Дни без записей не считаются: пропуск дневника не должен выглядеть как голодовка.
    static func nutritionStats(_ entries: [MealEntry], since start: Date) -> NutritionPeriodStats {
        let byDay = Dictionary(grouping: entries.filter { $0.date >= start }) { calendar.startOfDay(for: $0.date) }
        guard !byDay.isEmpty else {
            return NutritionPeriodStats(daysLogged: 0, averageKcal: 0, averageProtein: 0)
        }
        let kcal = byDay.values.reduce(0.0) { sum, day in sum + day.reduce(0) { $0 + $1.kcal } }
        let protein = byDay.values.reduce(0.0) { sum, day in sum + day.reduce(0) { $0 + $1.protein } }
        let count = Double(byDay.count)
        return NutritionPeriodStats(daysLogged: byDay.count, averageKcal: kcal / count, averageProtein: protein / count)
    }

    /// Объём одной тренировки: сумма «вес × повторения» по выполненным подходам.
    static func volume(of workout: Workout) -> Double {
        workout.workoutExercises.reduce(0.0) { sum, item in
            sum + item.completedSets.reduce(0.0) { $0 + $1.weight * Double($1.reps) }
        }
    }

    private static func finished(_ workouts: [Workout], since start: Date) -> [Workout] {
        workouts.filter { $0.isFinished && $0.date >= start }
    }
}
