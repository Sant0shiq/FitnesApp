import Foundation

/// Активность одного дня для графика на главной.
struct ActivityDayStat: Identifiable, Equatable {
    let day: Date
    /// Минуты тренировок (по времени начала и завершения) плюс кардио из «Активности».
    let activeMinutes: Int
    let steps: Int
    let activeKcal: Double
    let hasWorkout: Bool

    var id: Date { day }
}

/// Активность за 7 дней, заканчивая выбранным днём. Строится только из данных приложения:
/// тренировки, шаги и кардио (вручную или из Apple Health, если он доступен).
enum ActivityWeek {
    /// Незавершённая тренировка или тренировка без времени завершения считается так.
    static let unfinishedWorkoutMinutes = 0
    /// Защита от забытой «в процессе» тренировки: больше 4 часов не считаем.
    static let maxWorkoutMinutes = 240

    static func make(endingAt day: Date, workouts: [Workout], activity: [DailyActivity], calendar: Calendar = .current) -> [ActivityDayStat] {
        let last = calendar.startOfDay(for: day)
        return (0..<7).reversed().compactMap { back -> ActivityDayStat? in
            guard let start = calendar.date(byAdding: .day, value: -back, to: last) else { return nil }
            let dayWorkouts = workouts.filter { calendar.isDate($0.date, inSameDayAs: start) }
            let dayActivity = activity.filter { calendar.isDate($0.day, inSameDayAs: start) }
            let workoutMinutes = dayWorkouts.reduce(0) { sum, workout in
                sum + min(maxWorkoutMinutes, max(0, workout.durationMinutes ?? unfinishedWorkoutMinutes))
            }
            return ActivityDayStat(
                day: start,
                activeMinutes: workoutMinutes + dayActivity.reduce(0) { $0 + max(0, $1.cardioMinutes) },
                steps: dayActivity.reduce(0) { $0 + max(0, $1.steps) },
                activeKcal: dayActivity.reduce(0) { $0 + max(0, $1.activeKcal) },
                hasWorkout: !dayWorkouts.isEmpty
            )
        }
    }

    static func isEmpty(_ days: [ActivityDayStat]) -> Bool {
        days.allSatisfy { $0.activeMinutes == 0 && $0.steps == 0 && !$0.hasWorkout }
    }

    /// Ккал по приёмам пищи для плиток на главной.
    static func kcalByMealType(_ meals: [MealEntry]) -> [MealType: Double] {
        meals.reduce(into: [:]) { $0[$1.mealType, default: 0] += $1.kcal }
    }
}
