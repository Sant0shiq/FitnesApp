import Foundation
import SwiftData

/// Почему блюдо нельзя сохранить или добавить в дневник. Текст показывается пользователю.
enum MealMenuError: LocalizedError, Equatable {
    case emptyName
    case duplicateName(String)
    case noIngredients
    case invalidGrams(String)
    case invalidPortions

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Введите название блюда."
        case .duplicateName(let name):
            return "Блюдо «\(name)» уже есть в «Моём меню»."
        case .noIngredients:
            return "Добавьте в блюдо хотя бы один продукт."
        case .invalidGrams(let name):
            return "Укажите вес продукта «\(name)» от 1 до \(Int(MealMenuService.maxIngredientGrams)) г."
        case .invalidPortions:
            return "Выберите количество порций."
        }
    }
}

/// Продукт и его вес для нового блюда.
struct MealDraftIngredient {
    let food: Food
    let grams: Double
}

/// «Моё меню»: сохранённые блюда из нескольких продуктов.
/// Схема данных не меняется: используются существующие `Meal` и `MealIngredient`.
/// Блюдо попадает в дневник ОДНОЙ записью с уже посчитанными КБЖУ, поэтому история
/// не меняется, если блюдо потом удалить.
enum MealMenuService {
    static let maxIngredientGrams = 5000.0
    static let maxPortions = 10.0
    /// Кнопки быстрого выбора порций.
    static let portionChoices: [Double] = [0.5, 1, 1.5, 2]

    /// Общий вес блюда, г.
    static func totalGrams(of meal: Meal) -> Double {
        liveIngredients(of: meal).reduce(0) { $0 + $1.grams }
    }

    /// КБЖУ указанного числа порций (1 порция — блюдо целиком).
    static func nutrition(of meal: Meal, portions: Double) -> NutritionValues {
        let whole = liveIngredients(of: meal).reduce(NutritionValues.zero) { $0 + $1.nutrition }
        return NutritionValues(
            kcal: whole.kcal * portions,
            protein: whole.protein * portions,
            fat: whole.fat * portions,
            carbs: whole.carbs * portions
        )
    }

    /// «½ порции», «1 порция», «1,5 порции».
    static func portionTitle(_ portions: Double) -> String {
        if portions == 0.5 { return "½ порции" }
        if portions == 1 { return "1 порция" }
        return "\(Fmt.compact(portions)) порции"
    }

    /// Сохраняет новое блюдо. КБЖУ продуктов копируются в ингредиенты,
    /// поэтому блюдо не изменится, если продукт потом поправить или удалить.
    @discardableResult
    static func createMeal(
        name: String,
        ingredients: [MealDraftIngredient],
        in context: ModelContext
    ) throws -> Meal {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw MealMenuError.emptyName }
        guard !ingredients.isEmpty else { throw MealMenuError.noIngredients }
        for ingredient in ingredients {
            guard ingredient.grams >= 1, ingredient.grams <= maxIngredientGrams else {
                throw MealMenuError.invalidGrams(ingredient.food.name)
            }
        }

        let existing = try context.fetch(FetchDescriptor<Meal>())
        if let same = existing.first(where: { $0.name.compare(trimmed, options: .caseInsensitive) == .orderedSame }) {
            throw MealMenuError.duplicateName(same.name)
        }

        return try DataStore.commit(context, action: "create meal") {
            let meal = Meal(name: trimmed)
            context.insert(meal)
            for draft in ingredients {
                let ingredient = MealIngredient(food: draft.food, grams: draft.grams)
                context.insert(ingredient)
                ingredient.meal = meal
            }
            return meal
        }
    }

    /// Изменяет сохранённое блюдо: название, вес оставленных продуктов, новые продукты.
    /// Продукты, которых нет в `kept`, убираются из блюда. У оставленных сохраняются прежние КБЖУ
    /// (как в момент добавления), даже если продукт в базе потом изменили или удалили.
    /// Записи дневника, уже добавленные из этого блюда, не меняются.
    static func updateMeal(
        _ meal: Meal,
        name: String,
        kept: [(ingredient: MealIngredient, grams: Double)],
        added: [MealDraftIngredient],
        in context: ModelContext
    ) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw MealMenuError.emptyName }
        guard !kept.isEmpty || !added.isEmpty else { throw MealMenuError.noIngredients }
        for item in kept where !(item.grams >= 1 && item.grams <= maxIngredientGrams) {
            throw MealMenuError.invalidGrams(item.ingredient.foodName)
        }
        for draft in added where !(draft.grams >= 1 && draft.grams <= maxIngredientGrams) {
            throw MealMenuError.invalidGrams(draft.food.name)
        }

        let currentID = meal.persistentModelID
        let existing = try context.fetch(FetchDescriptor<Meal>())
        if let same = existing.first(where: {
            $0.persistentModelID != currentID && $0.name.compare(trimmed, options: .caseInsensitive) == .orderedSame
        }) {
            throw MealMenuError.duplicateName(same.name)
        }

        let keptIDs = Set(kept.map { $0.ingredient.persistentModelID })
        try DataStore.commit(context, action: "update meal") {
            meal.name = trimmed
            for ingredient in liveIngredients(of: meal) where !keptIDs.contains(ingredient.persistentModelID) {
                context.delete(ingredient)
            }
            for item in kept {
                item.ingredient.grams = item.grams
            }
            for draft in added {
                let ingredient = MealIngredient(food: draft.food, grams: draft.grams)
                context.insert(ingredient)
                ingredient.meal = meal
            }
        }
    }

    /// Добавляет блюдо в дневник одной записью. Само блюдо не меняется.
    @discardableResult
    static func addToDiary(
        _ meal: Meal,
        portions: Double,
        day: Date,
        mealType: MealType,
        in context: ModelContext
    ) throws -> MealEntry {
        guard portions > 0, portions <= maxPortions else { throw MealMenuError.invalidPortions }
        guard !liveIngredients(of: meal).isEmpty else { throw MealMenuError.noIngredients }

        let grams = totalGrams(of: meal) * portions
        let values = nutrition(of: meal, portions: portions)
        let name = meal.name
        let eaten = PantryConsumption.ingredients(of: meal, portions: portions)
        return try DataStore.commit(context, action: "add meal from menu") {
            let entry = MealEntry(
                date: DayRange.entryDate(for: day),
                mealType: mealType,
                name: name,
                grams: grams,
                nutrition: values
            )
            context.insert(entry)
            try PantryConsumption.consume(eaten, in: context)
            return entry
        }
    }

    /// Удаляет блюдо из «Моего меню» вместе с его составом. Записи дневника остаются.
    static func delete(_ meal: Meal, in context: ModelContext) throws {
        try DataStore.commit(context, action: "delete meal") {
            context.delete(meal)
        }
    }

    private static func liveIngredients(of meal: Meal) -> [MealIngredient] {
        meal.ingredients.filter { !$0.isDeleted }
    }
}
