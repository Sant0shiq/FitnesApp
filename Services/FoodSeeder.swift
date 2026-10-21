import Foundation
import SwiftData

/// Встроенная база продуктов. Все значения — на 100 г.
/// Крупы указаны в СУХОМ виде, мясо и рыба — в СЫРОМ (так точнее взвешивать).
/// Значения средние, по типичным таблицам калорийности. Любой продукт можно поправить
/// в списке продуктов (смахнуть влево → «Изменить»).
enum FoodSeeder {
    struct Item {
        let name: String
        let category: String
        let kcal: Double
        let protein: Double
        let fat: Double
        let carbs: Double
        var gramsPerPiece: Double? = nil
    }

    static var items: [Item] {
        [
            Item(name: "Куриная грудка (сырая)", category: "Мясо и рыба", kcal: 110, protein: 23.1, fat: 1.2, carbs: 0),
            Item(name: "Говядина постная (сырая)", category: "Мясо и рыба", kcal: 187, protein: 18.9, fat: 12.4, carbs: 0),
            Item(name: "Рыба белая, треска (сырая)", category: "Мясо и рыба", kcal: 78, protein: 17.7, fat: 0.7, carbs: 0),
            Item(name: "Яйцо куриное", category: "Молочные и яйца", kcal: 157, protein: 12.7, fat: 11.5, carbs: 0.7, gramsPerPiece: 55),
            Item(name: "Творог 5%", category: "Молочные и яйца", kcal: 121, protein: 17.2, fat: 5, carbs: 1.8),
            Item(name: "Греческий йогурт 2%", category: "Молочные и яйца", kcal: 66, protein: 9, fat: 2, carbs: 3.6),
            Item(name: "Молоко 2,5%", category: "Молочные и яйца", kcal: 52, protein: 2.8, fat: 2.5, carbs: 4.7),
            Item(name: "Рис белый (сухой)", category: "Крупы и гарниры", kcal: 344, protein: 6.7, fat: 0.7, carbs: 78.9),
            Item(name: "Гречка (сухая)", category: "Крупы и гарниры", kcal: 313, protein: 12.6, fat: 3.3, carbs: 62.1),
            Item(name: "Овсяные хлопья (сухие)", category: "Крупы и гарниры", kcal: 352, protein: 12.3, fat: 6.1, carbs: 59.5),
            Item(name: "Картофель (сырой)", category: "Крупы и гарниры", kcal: 77, protein: 2, fat: 0.4, carbs: 16.3),
            Item(name: "Банан", category: "Овощи и фрукты", kcal: 96, protein: 1.5, fat: 0.5, carbs: 21, gramsPerPiece: 120),
            Item(name: "Яблоко", category: "Овощи и фрукты", kcal: 47, protein: 0.4, fat: 0.4, carbs: 9.8, gramsPerPiece: 160),
            Item(name: "Овощи свежие (микс)", category: "Овощи и фрукты", kcal: 25, protein: 1.2, fat: 0.2, carbs: 4.5),
            Item(name: "Сывороточный протеин", category: "Другое", kcal: 380, protein: 75, fat: 6, carbs: 8, gramsPerPiece: 30),
            Item(name: "Орехи грецкие", category: "Другое", kcal: 654, protein: 15.2, fat: 65.2, carbs: 7)
        ]
    }

    /// Добавляет недостающие встроенные продукты. Безопасно вызывать при каждом запуске:
    /// уже существующие продукты (по названию) не дублируются, твои правки не затираются.
    static func seedIfNeeded(in context: ModelContext) {
        let descriptor = FetchDescriptor<Food>(predicate: #Predicate<Food> { $0.isCustom == false })
        let existing = (try? context.fetch(descriptor)) ?? []
        let existingNames = Set(existing.map(\.name))

        var inserted = false
        for item in items where !existingNames.contains(item.name) {
            let food = Food(
                name: item.name,
                category: item.category,
                kcalPer100g: item.kcal,
                proteinPer100g: item.protein,
                fatPer100g: item.fat,
                carbsPer100g: item.carbs,
                gramsPerPiece: item.gramsPerPiece,
                isCustom: false
            )
            context.insert(food)
            inserted = true
        }
        if inserted {
            try? context.save()
        }
    }
}
