import Foundation

/// Готовит все цифры для главного экрана.
struct DashboardViewModel {
    let goals: Goals

    let latestWaist: Double?
    /// Изменение талии за 30 дней (последний замер минус замер ~месяц назад, допуск ±7 дней).
    let waistChange30: Double?

    let nutritionToday: NutritionValues
    let hasNutritionToday: Bool
    let waterTodayMl: Int
    let stepsToday: Int?
    let workoutToday: Workout?

    /// Все массивы, кроме талии, уже отфильтрованы за выбранный день.
    init(
        waists: [WaistEntry],
        mealsToday: [MealEntry],
        waterToday: [WaterEntry],
        activityToday: [DailyActivity],
        workoutsToday: [Workout],
        goals: Goals
    ) {
        self.goals = goals

        // Тот же расчёт, что на экране «Талия» (этап 5).
        let waistPoints = WaistAnalytics.dailyPoints(from: waists)
        latestWaist = waistPoints.last?.centimeters
        waistChange30 = WaistAnalytics.change(overDays: 30, points: waistPoints)

        nutritionToday = mealsToday.reduce(NutritionValues.zero) { $0 + $1.nutrition }
        hasNutritionToday = !mealsToday.isEmpty
        waterTodayMl = waterToday.reduce(0) { $0 + $1.milliliters }
        stepsToday = activityToday.isEmpty ? nil : activityToday.reduce(0) { $0 + $1.steps }
        workoutToday = workoutsToday.first
    }
}
