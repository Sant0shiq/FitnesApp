import XCTest
import SwiftData
@testable import FitnessApp

/// «Моё меню»: изменение сохранённого блюда.
@MainActor
final class MealMenuEditTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func food(_ name: String, kcal: Double, in context: ModelContext) -> Food {
        let food = Food(name: name, kcalPer100g: kcal, proteinPer100g: 10, fatPer100g: 5, carbsPer100g: 20)
        context.insert(food)
        return food
    }

    /// Курица 200 г (110 ккал/100 г) + рис 100 г (344 ккал/100 г) = 564 ккал.
    private func makeMeal(_ context: ModelContext) throws -> (Meal, chicken: MealIngredient, rice: MealIngredient) {
        let meal = try MealMenuService.createMeal(
            name: "Курица с рисом",
            ingredients: [
                MealDraftIngredient(food: food("Курица", kcal: 110, in: context), grams: 200),
                MealDraftIngredient(food: food("Рис", kcal: 344, in: context), grams: 100)
            ],
            in: context
        )
        let chicken = try XCTUnwrap(meal.ingredients.first { $0.foodName == "Курица" })
        let rice = try XCTUnwrap(meal.ingredients.first { $0.foodName == "Рис" })
        return (meal, chicken, rice)
    }

    private func assertThrows(_ expected: MealMenuError, _ action: () throws -> Void, line: UInt = #line) {
        XCTAssertThrowsError(try action(), line: line) { error in
            XCTAssertEqual(error as? MealMenuError, expected, line: line)
        }
    }

    func testUpdateRenamesChangesGramsRemovesAndAdds() throws {
        let context = try makeContext()
        let (meal, chicken, _) = try makeMeal(context)
        let salad = food("Овощи", kcal: 25, in: context)

        try MealMenuService.updateMeal(
            meal,
            name: " Курица с овощами ",
            kept: [(chicken, 150)],
            added: [MealDraftIngredient(food: salad, grams: 200)],
            in: context
        )

        XCTAssertEqual(meal.name, "Курица с овощами")
        XCTAssertEqual(Set(meal.ingredients.filter { !$0.isDeleted }.map(\.foodName)), ["Курица", "Овощи"])
        XCTAssertEqual(MealMenuService.totalGrams(of: meal), 350, accuracy: 0.001)
        XCTAssertEqual(MealMenuService.nutrition(of: meal, portions: 1).kcal, 215, accuracy: 0.001)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealIngredient>()), 2)
        XCTAssertFalse(context.hasChanges)
    }

    func testKeptIngredientKeepsSavedValuesEvenIfFoodChanged() throws {
        let context = try makeContext()
        let (meal, chicken, rice) = try makeMeal(context)
        try XCTUnwrap(chicken.food).kcalPer100g = 999
        try context.save()

        try MealMenuService.updateMeal(meal, name: meal.name, kept: [(chicken, 200), (rice, 100)], added: [], in: context)

        XCTAssertEqual(MealMenuService.nutrition(of: meal, portions: 1).kcal, 564, accuracy: 0.001)
    }

    func testUpdateValidatesAndChangesNothingOnError() throws {
        let context = try makeContext()
        let (meal, chicken, rice) = try makeMeal(context)
        _ = try MealMenuService.createMeal(
            name: "Омлет",
            ingredients: [MealDraftIngredient(food: food("Яйцо", kcal: 157, in: context), grams: 110)],
            in: context
        )

        assertThrows(.emptyName) {
            try MealMenuService.updateMeal(meal, name: " ", kept: [(chicken, 200)], added: [], in: context)
        }
        assertThrows(.noIngredients) {
            try MealMenuService.updateMeal(meal, name: "Пусто", kept: [], added: [], in: context)
        }
        assertThrows(.invalidGrams("Рис")) {
            try MealMenuService.updateMeal(meal, name: "Курица с рисом", kept: [(chicken, 200), (rice, 0)], added: [], in: context)
        }
        assertThrows(.duplicateName("Омлет")) {
            try MealMenuService.updateMeal(meal, name: "омлет", kept: [(chicken, 200)], added: [], in: context)
        }

        XCTAssertEqual(meal.name, "Курица с рисом")
        XCTAssertEqual(MealMenuService.totalGrams(of: meal), 300, accuracy: 0.001)
    }

    func testKeepingOwnNameIsNotADuplicate() throws {
        let context = try makeContext()
        let (meal, chicken, rice) = try makeMeal(context)
        try MealMenuService.updateMeal(meal, name: "курица с рисом", kept: [(chicken, 250), (rice, 100)], added: [], in: context)
        XCTAssertEqual(meal.name, "курица с рисом")
    }

    func testDiaryEntriesFromMealDoNotChange() throws {
        let context = try makeContext()
        let (meal, chicken, _) = try makeMeal(context)
        try MealMenuService.addToDiary(meal, portions: 1, day: .now, mealType: .lunch, in: context)

        try MealMenuService.updateMeal(meal, name: "Только курица", kept: [(chicken, 100)], added: [], in: context)

        let entries = try context.fetch(FetchDescriptor<MealEntry>())
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.name, "Курица с рисом")
        XCTAssertEqual(entries.first?.kcal ?? 0, 564, accuracy: 0.001)
    }
}
