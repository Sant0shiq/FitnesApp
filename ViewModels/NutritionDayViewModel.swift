import Foundation

/// Готовит цифры для экрана «Питание» за один день: итоги и записи по приёмам пищи.
struct NutritionDayViewModel {
    let goals: Goals
    let totals: NutritionValues
    let isEmpty: Bool
    private let byMeal: [MealType: [MealEntry]]

    init(entries: [MealEntry], goals: Goals) {
        self.goals = goals
        totals = entries.reduce(NutritionValues.zero) { $0 + $1.nutrition }
        isEmpty = entries.isEmpty
        byMeal = Dictionary(grouping: entries) { $0.mealType }
    }

    /// Записи одного приёма пищи по времени.
    func entries(for type: MealType) -> [MealEntry] {
        (byMeal[type] ?? []).sorted { $0.date < $1.date }
    }

    /// Итог одного приёма пищи.
    func totals(for type: MealType) -> NutritionValues {
        entries(for: type).reduce(NutritionValues.zero) { $0 + $1.nutrition }
    }
}
