import XCTest
import SwiftData
@testable import FitnessApp

/// «Моё меню»: создание блюда, добавление в дневник одной записью, удаление.
@MainActor
final class MealMenuServiceTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func food(_ name: String, kcal: Double, protein: Double, fat: Double, carbs: Double, in context: ModelContext) -> Food {
        let food = Food(name: name, kcalPer100g: kcal, proteinPer100g: protein, fatPer100g: fat, carbsPer100g: carbs)
        context.insert(food)
        return food
    }

    /// Курица 200 г (220 ккал, Б 46) + рис 100 г (344 ккал, У 78): всего 300 г, 564 ккал.
    private func makeChickenRice(_ context: ModelContext) throws -> Meal {
        let chicken = food("Курица", kcal: 110, protein: 23, fat: 1, carbs: 0, in: context)
        let rice = food("Рис", kcal: 344, protein: 7, fat: 1, carbs: 78, in: context)
        return try MealMenuService.createMeal(
            name: " Курица с рисом ",
            ingredients: [
                MealDraftIngredient(food: chicken, grams: 200),
                MealDraftIngredient(food: rice, grams: 100)
            ],
            in: context
        )
    }

    private func assertThrows(_ expected: MealMenuError, _ action: () throws -> Void, line: UInt = #line) {
        XCTAssertThrowsError(try action(), line: line) { error in
            XCTAssertEqual(error as? MealMenuError, expected, line: line)
        }
    }

    // MARK: - Создание

    func testCreateMealSavesIngredientsAndTotals() throws {
        let context = try makeContext()
        let meal = try makeChickenRice(context)

        XCTAssertEqual(meal.name, "Курица с рисом")
        XCTAssertEqual(meal.ingredients.count, 2)
        XCTAssertEqual(MealMenuService.totalGrams(of: meal), 300, accuracy: 0.001)
        let whole = MealMenuService.nutrition(of: meal, portions: 1)
        XCTAssertEqual(whole.kcal, 564, accuracy: 0.001)
        XCTAssertEqual(whole.protein, 53, accuracy: 0.001)
        XCTAssertEqual(whole.carbs, 78, accuracy: 0.001)
        XCTAssertFalse(context.hasChanges)
    }

    func testCreateMealRejectsBadInputWithoutSavingAnything() throws {
        let context = try makeContext()
        let rice = food("Рис", kcal: 344, protein: 7, fat: 1, carbs: 78, in: context)
        try context.save()

        assertThrows(.emptyName) {
            _ = try MealMenuService.createMeal(name: "  ", ingredients: [MealDraftIngredient(food: rice, grams: 100)], in: context)
        }
        assertThrows(.noIngredients) {
            _ = try MealMenuService.createMeal(name: "Пусто", ingredients: [], in: context)
        }
        assertThrows(.invalidGrams("Рис")) {
            _ = try MealMenuService.createMeal(name: "Ноль", ingredients: [MealDraftIngredient(food: rice, grams: 0)], in: context)
        }
        assertThrows(.invalidGrams("Рис")) {
            _ = try MealMenuService.createMeal(name: "Много", ingredients: [MealDraftIngredient(food: rice, grams: 5001)], in: context)
        }

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Meal>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealIngredient>()), 0)
    }

    func testCreateMealRejectsDuplicateName() throws {
        let context = try makeContext()
        _ = try makeChickenRice(context)
        let rice = food("Рис бурый", kcal: 330, protein: 7, fat: 2, carbs: 72, in: context)

        assertThrows(.duplicateName("Курица с рисом")) {
            _ = try MealMenuService.createMeal(
                name: "курица с рисом",
                ingredients: [MealDraftIngredient(food: rice, grams: 100)],
                in: context
            )
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Meal>()), 1)
    }

    // MARK: - Дневник

    func testAddToDiaryCreatesSingleEntryScaledByPortions() throws {
        let context = try makeContext()
        let meal = try makeChickenRice(context)

        let entry = try MealMenuService.addToDiary(meal, portions: 1.5, day: .now, mealType: .dinner, in: context)

        let entries = try context.fetch(FetchDescriptor<MealEntry>())
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entry.name, "Курица с рисом")
        XCTAssertEqual(entry.mealType, .dinner)
        XCTAssertEqual(entry.grams, 450, accuracy: 0.001)
        XCTAssertEqual(entry.kcal, 846, accuracy: 0.001)
        XCTAssertEqual(entry.protein, 79.5, accuracy: 0.001)
        // Само блюдо не изменилось.
        XCTAssertEqual(MealMenuService.totalGrams(of: meal), 300, accuracy: 0.001)
        XCTAssertFalse(context.hasChanges)
    }

    func testAddToDiaryRejectsInvalidPortions() throws {
        let context = try makeContext()
        let meal = try makeChickenRice(context)

        assertThrows(.invalidPortions) {
            _ = try MealMenuService.addToDiary(meal, portions: 0, day: .now, mealType: .lunch, in: context)
        }
        assertThrows(.invalidPortions) {
            _ = try MealMenuService.addToDiary(meal, portions: 11, day: .now, mealType: .lunch, in: context)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealEntry>()), 0)
    }

    // MARK: - Сохранность данных

    func testMealKeepsItsValuesWhenFoodIsEditedOrDeleted() throws {
        let context = try makeContext()
        let meal = try makeChickenRice(context)
        let foods = try context.fetch(FetchDescriptor<Food>())

        for item in foods {
            item.kcalPer100g = 999
        }
        try context.save()
        XCTAssertEqual(MealMenuService.nutrition(of: meal, portions: 1).kcal, 564, accuracy: 0.001)

        for item in foods {
            context.delete(item)
        }
        try context.save()
        XCTAssertEqual(meal.ingredients.count, 2)
        XCTAssertEqual(MealMenuService.nutrition(of: meal, portions: 1).kcal, 564, accuracy: 0.001)
    }

    func testDeletingMealKeepsDiaryEntriesAndFoods() throws {
        let context = try makeContext()
        let meal = try makeChickenRice(context)
        try MealMenuService.addToDiary(meal, portions: 1, day: .now, mealType: .lunch, in: context)

        try MealMenuService.delete(meal, in: context)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Meal>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealIngredient>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Food>()), 2)
        let entries = try context.fetch(FetchDescriptor<MealEntry>())
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.kcal ?? 0, 564, accuracy: 0.001)
    }

    func testPortionTitles() {
        XCTAssertEqual(MealMenuService.portionChoices.map(MealMenuService.portionTitle),
                       ["½ порции", "1 порция", "\(Fmt.compact(1.5)) порции", "2 порции"])
    }
}
