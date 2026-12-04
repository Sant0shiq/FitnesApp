import Foundation
import SwiftData

/// Продукт из базы (встроенный или созданный пользователем). Значения указаны на 100 г.
@Model
final class Food {
    var name: String = ""
    var category: String = ""
    var kcalPer100g: Double = 0
    var proteinPer100g: Double = 0
    var fatPer100g: Double = 0
    var carbsPer100g: Double = 0
    /// Вес одной штуки в граммах (например, яйцо ≈ 55 г). Для весовых продуктов — nil.
    var gramsPerPiece: Double? = nil
    /// true — продукт создан пользователем, false — из встроенной базы.
    var isCustom: Bool = false
    var isFavorite: Bool = false
    /// Когда продукт добавляли в дневник последний раз (для списка «Недавние»).
    var lastUsedAt: Date? = nil
    /// Сколько граммов добавляли в прошлый раз — подставляется автоматически.
    var lastGrams: Double? = nil
    /// Штрихкод упаковки (EAN/UPC), если продукт добавлен сканером. Появился в схеме версии 2.
    var barcode: String? = nil
    /// Ингредиенты сохранённых блюд, где используется этот продукт.
    /// При удалении продукта ссылка у ингредиентов просто очищается (nullify),
    /// а сами ингредиенты и блюда остаются со своими сохранёнными данными.
    @Relationship(deleteRule: .nullify, inverse: \MealIngredient.food)
    var mealIngredients: [MealIngredient] = []

    init(
        name: String,
        category: String = "",
        kcalPer100g: Double,
        proteinPer100g: Double,
        fatPer100g: Double,
        carbsPer100g: Double,
        gramsPerPiece: Double? = nil,
        isCustom: Bool = false
    ) {
        self.name = name
        self.category = category
        self.kcalPer100g = kcalPer100g
        self.proteinPer100g = proteinPer100g
        self.fatPer100g = fatPer100g
        self.carbsPer100g = carbsPer100g
        self.gramsPerPiece = gramsPerPiece
        self.isCustom = isCustom
    }

    /// Калории и БЖУ для указанного количества граммов.
    func nutrition(forGrams grams: Double) -> NutritionValues {
        let factor = grams / 100
        return NutritionValues(
            kcal: kcalPer100g * factor,
            protein: proteinPer100g * factor,
            fat: fatPer100g * factor,
            carbs: carbsPer100g * factor
        )
    }
}
