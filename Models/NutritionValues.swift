import Foundation

/// Калории и БЖУ. Обычная структура (не хранится в базе), используется для подсчётов.
struct NutritionValues: Equatable {
    var kcal: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var carbs: Double = 0

    static let zero = NutritionValues()

    static func + (lhs: NutritionValues, rhs: NutritionValues) -> NutritionValues {
        NutritionValues(
            kcal: lhs.kcal + rhs.kcal,
            protein: lhs.protein + rhs.protein,
            fat: lhs.fat + rhs.fat,
            carbs: lhs.carbs + rhs.carbs
        )
    }
}
