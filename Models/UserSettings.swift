import Foundation
import SwiftData

/// Личные цели и параметры. В базе всегда одна такая запись.
@Model
final class UserSettings {
    var heightCm: Double = 190
    var age: Int = 31
    var startWeight: Double = 110

    var calorieGoal: Int = 2750
    var proteinGoal: Int = 200
    var fatGoal: Int = 80
    var carbsGoal: Int = 290

    var stepsGoalMin: Int = 8000
    var stepsGoalMax: Int = 10000
    var waterGoalMl: Int = 3000

    /// Целевой темп снижения веса, кг в неделю.
    var paceMinKgPerWeek: Double = 0.4
    var paceMaxKgPerWeek: Double = 0.7

    // Анкета для расчёта нормы (появилась в схеме версии 2). Пусто — анкета ещё не заполнена.
    /// Пол для формулы обмена: "male" или "female".
    var sexRaw: String = ""
    /// Уровень активности: "sedentary", "light", "moderate", "high", "veryHigh".
    var activityLevelRaw: String = ""
    /// Цель: "lose" (похудение), "maintain" (поддержание), "gain" (набор).
    var goalRaw: String = ""

    init() {}
}
