import Foundation
import SwiftData

/// Сохранённое блюдо из раздела «Моё меню», например «Курица + рис».
@Model
final class Meal {
    var name: String = ""
    var createdAt: Date = Date.now
    @Relationship(deleteRule: .cascade, inverse: \MealIngredient.meal)
    var ingredients: [MealIngredient] = []

    init(name: String) {
        self.name = name
    }

    /// Общие калории и БЖУ блюда.
    var nutrition: NutritionValues {
        ingredients.reduce(NutritionValues.zero) { $0 + $1.nutrition }
    }
}

/// Один продукт внутри сохранённого блюда: продукт + граммы.
/// Название и КБЖУ продукта копируются сюда при добавлении в блюдо.
/// Поэтому блюдо считается по сохранённым данным и не ломается,
/// если продукт потом изменят или удалят из базы.
@Model
final class MealIngredient {
    var grams: Double = 0
    /// Ссылка на продукт в базе. Становится nil, если продукт удалили (см. Food.mealIngredients).
    var food: Food?
    var meal: Meal?

    /// Сохранённые данные продукта (на 100 г) на момент добавления в блюдо.
    var foodName: String = ""
    var kcalPer100g: Double = 0
    var proteinPer100g: Double = 0
    var fatPer100g: Double = 0
    var carbsPer100g: Double = 0

    init(food: Food, grams: Double) {
        self.food = food
        self.grams = grams
        self.foodName = food.name
        self.kcalPer100g = food.kcalPer100g
        self.proteinPer100g = food.proteinPer100g
        self.fatPer100g = food.fatPer100g
        self.carbsPer100g = food.carbsPer100g
    }

    /// КБЖУ ингредиента — всегда из сохранённых данных, а не из живого продукта.
    var nutrition: NutritionValues {
        let factor = grams / 100
        return NutritionValues(
            kcal: kcalPer100g * factor,
            protein: proteinPer100g * factor,
            fat: fatPer100g * factor,
            carbs: carbsPer100g * factor
        )
    }
}
