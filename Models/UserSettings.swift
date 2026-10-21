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

    init() {}
}
