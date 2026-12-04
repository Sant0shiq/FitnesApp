import XCTest
import SwiftData
@testable import FitnessApp

/// Списание из «Дома есть» при записи еды.
@MainActor
final class PantryConsumptionTests: XCTestCase {
    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: PantryConsumption.enabledKey)
    }

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func pantry(_ name: String, _ grams: Double, in context: ModelContext) -> PantryItem {
        let item = PantryItem(name: name, grams: grams, updatedAt: .distantPast)
        context.insert(item)
        return item
    }

    func testEnabledByDefault() {
        XCTAssertTrue(PantryConsumption.isEnabled())
    }

    func testConsumeMatchesByNameAndNeverGoesBelowZero() throws {
        let context = try makeContext()
        let rice = pantry("Рис", 500, in: context)
        let eggs = pantry("Яйцо куриное", 120, in: context)
        let milk = pantry("Молоко", 1000, in: context)
        try context.save()

        let taken = try PantryConsumption.consume([
            ShoppingNeed(name: "  рис ", grams: 150),
            ShoppingNeed(name: "Яйцо куриное", grams: 200),
            ShoppingNeed(name: "Хлеб", grams: 50)
        ], in: context, enabled: true)

        XCTAssertEqual(rice.grams, 350, accuracy: 0.01)
        XCTAssertEqual(eggs.grams, 0, accuracy: 0.01, "не ниже нуля")
        XCTAssertEqual(milk.grams, 1000, accuracy: 0.01)
        XCTAssertEqual(taken, [ShoppingNeed(name: "  рис ", grams: 150), ShoppingNeed(name: "Яйцо куриное", grams: 120)])
        XCTAssertEqual(try context.fetch(FetchDescriptor<PantryItem>()).count, 3, "закончившийся продукт остаётся в списке")
        XCTAssertGreaterThan(rice.updatedAt, .distantPast)
    }

    func testDisabledChangesNothing() throws {
        let context = try makeContext()
        let rice = pantry("Рис", 500, in: context)
        let taken = try PantryConsumption.consume([ShoppingNeed(name: "Рис", grams: 100)], in: context, enabled: false)
        XCTAssertTrue(taken.isEmpty)
        XCTAssertEqual(rice.grams, 500)
    }

    func testAddingMenuMealConsumesIngredients() throws {
        let context = try makeContext()
        let rice = Food(name: "Рис", kcalPer100g: 350, proteinPer100g: 7, fatPer100g: 1, carbsPer100g: 78)
        let chicken = Food(name: "Курица", kcalPer100g: 110, proteinPer100g: 23, fatPer100g: 2, carbsPer100g: 0)
        context.insert(rice)
        context.insert(chicken)
        let meal = Meal(name: "Курица с рисом")
        context.insert(meal)
        for (food, grams) in [(rice, 80.0), (chicken, 150.0)] {
            let ingredient = MealIngredient(food: food, grams: grams)
            context.insert(ingredient)
            ingredient.meal = meal
        }
        let stockRice = pantry("Рис", 1000, in: context)
        let stockChicken = pantry("Курица", 200, in: context)
        try context.save()

        try MealMenuService.addToDiary(meal, portions: 2, day: .now, mealType: .lunch, in: context)

        XCTAssertEqual(stockRice.grams, 840, accuracy: 0.01)
        XCTAssertEqual(stockChicken.grams, 0, accuracy: 0.01)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealEntry>()).count, 1)
    }
}
