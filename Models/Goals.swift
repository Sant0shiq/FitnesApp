import Foundation

/// Цели в виде простой структуры, удобной для экранов.
/// Если настройки ещё не созданы, используются стартовые значения.
struct Goals {
    var calories: Int = 2750
    var protein: Int = 200
    var fat: Int = 80
    var carbs: Int = 290
    var stepsMin: Int = 8000
    var stepsMax: Int = 10000
    var waterMl: Int = 3000
    var paceMin: Double = 0.4
    var paceMax: Double = 0.7

    init() {}

    init(settings: UserSettings?) {
        guard let s = settings else { return }
        calories = s.calorieGoal
        protein = s.proteinGoal
        fat = s.fatGoal
        carbs = s.carbsGoal
        stepsMin = s.stepsGoalMin
        stepsMax = s.stepsGoalMax
        waterMl = s.waterGoalMl
        paceMin = s.paceMinKgPerWeek
        paceMax = s.paceMaxKgPerWeek
    }
}
