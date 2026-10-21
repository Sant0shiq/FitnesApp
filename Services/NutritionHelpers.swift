import Foundation

extension NutritionValues {
    /// Умножить все значения на коэффициент (например, граммы / 100).
    func scaled(by factor: Double) -> NutritionValues {
        NutritionValues(
            kcal: kcal * factor,
            protein: protein * factor,
            fat: fat * factor,
            carbs: carbs * factor
        )
    }
}

extension Food {
    /// Значения продукта на 100 г.
    var per100g: NutritionValues {
        NutritionValues(kcal: kcalPer100g, protein: proteinPer100g, fat: fatPer100g, carbs: carbsPer100g)
    }
}

extension Fmt {
    /// Число без лишних нулей: 46.0 → «46», 4.25 → «4,3».
    static func compact(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
    }

    /// «Б 46 · Ж 4,3 · У 0»
    static func macros(_ values: NutritionValues) -> String {
        "Б \(compact(values.protein)) · Ж \(compact(values.fat)) · У \(compact(values.carbs))"
    }
}
