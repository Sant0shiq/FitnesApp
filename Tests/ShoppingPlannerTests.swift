import XCTest
import SwiftData
@testable import FitnessApp

/// Недельный закуп и «Дома есть».
@MainActor
final class ShoppingPlannerTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func food(_ name: String, in context: ModelContext) -> Food {
        let food = Food(name: name, kcalPer100g: 100, proteinPer100g: 10, fatPer100g: 1, carbsPer100g: 10)
        context.insert(food)
        return food
    }

    private func meal(_ name: String, _ parts: [(Food, Double)], in context: ModelContext) -> Meal {
        let meal = Meal(name: name)
        context.insert(meal)
        for (food, grams) in parts {
            let ingredient = MealIngredient(food: food, grams: grams)
            context.insert(ingredient)
            ingredient.meal = meal
        }
        return meal
    }

    func testNeedsSumAcrossMealsAndPortions() throws {
        let context = try makeContext()
        let rice = food("Рис", in: context)
        let chicken = food("Курица", in: context)
        let a = meal("Курица с рисом", [(rice, 100), (chicken, 200)], in: context)
        let b = meal("Рис с овощами", [(rice, 80)], in: context)
        let needs = ShoppingPlanner.needs([MenuSelection(meal: a, portions: 3), MenuSelection(meal: b, portions: 2), MenuSelection(meal: b, portions: 0)])
        XCTAssertEqual(needs, [ShoppingNeed(name: "Курица", grams: 600), ShoppingNeed(name: "Рис", grams: 460)])
    }

    func testMissingSubtractsPantryIgnoringCase() {
        let needs = [ShoppingNeed(name: "Рис", grams: 460), ShoppingNeed(name: "Курица", grams: 600), ShoppingNeed(name: "Соль", grams: 5)]
        let pantry = [PantryItem(name: " рис ", grams: 500), PantryItem(name: "Курица", grams: 150.4), PantryItem(name: "Соль", grams: 4.8)]
        XCTAssertEqual(ShoppingPlanner.missing(needs, pantry: pantry), [ShoppingNeed(name: "Курица", grams: 450)])
    }

    func testRebuildReplacesOnlyUnboughtMenuRows() throws {
        let context = try makeContext()
        let rice = food("Рис", in: context)
        let dish = meal("Рис", [(rice, 100)], in: context)
        try ShoppingPlanner.addManual(name: "Хлеб", grams: 500, in: context)
        try ShoppingPlanner.rebuild(from: [MenuSelection(meal: dish, portions: 2)], in: context)
        try ShoppingPlanner.rebuild(from: [MenuSelection(meal: dish, portions: 5)], in: context)

        let items = try context.fetch(FetchDescriptor<ShoppingItem>(sortBy: [SortDescriptor(\.name)]))
        XCTAssertEqual(items.map(\.name), ["Рис", "Хлеб"])
        XCTAssertEqual(items.first?.grams, 500)
        XCTAssertEqual(items.last?.fromMenu, false)
    }

    func testBoughtGoesToPantryAndBack() throws {
        let context = try makeContext()
        try ShoppingPlanner.setPantry(name: "Рис", grams: 200, in: context)
        try ShoppingPlanner.addManual(name: "рис", grams: 300, in: context)
        try ShoppingPlanner.addManual(name: "Яйца", grams: 600, in: context)
        let items = try context.fetch(FetchDescriptor<ShoppingItem>(sortBy: [SortDescriptor(\.name)]))
        let rice = try XCTUnwrap(items.first { $0.name == "рис" })
        let eggs = try XCTUnwrap(items.first { $0.name == "Яйца" })

        try ShoppingPlanner.setBought(rice, true, in: context)
        try ShoppingPlanner.setBought(rice, true, in: context) // повтор не удваивает
        try ShoppingPlanner.setBought(eggs, true, in: context)
        var pantry = try context.fetch(FetchDescriptor<PantryItem>(sortBy: [SortDescriptor(\.name)]))
        XCTAssertEqual(pantry.map(\.grams), [500, 600])

        try ShoppingPlanner.setBought(eggs, false, in: context)
        pantry = try context.fetch(FetchDescriptor<PantryItem>())
        XCTAssertEqual(pantry.map(\.name), ["Рис"], "яйца ушли из запасов целиком")

        try ShoppingPlanner.clearBought(in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ShoppingItem>()).map(\.name), ["Яйца"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<PantryItem>()).first?.grams, 500, "запасы остаются")
    }

    func testSetPantryValidatesAndRemovesAtZero() throws {
        let context = try makeContext()
        XCTAssertThrowsError(try ShoppingPlanner.setPantry(name: "  ", grams: 10, in: context))
        XCTAssertThrowsError(try ShoppingPlanner.addManual(name: "Рис", grams: 0, in: context))
        try ShoppingPlanner.setPantry(name: "Рис", grams: 300, in: context)
        try ShoppingPlanner.setPantry(name: "РИС", grams: 250, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<PantryItem>()).map(\.grams), [250])
        try ShoppingPlanner.setPantry(name: "рис", grams: 0, in: context)
        XCTAssertTrue(try context.fetch(FetchDescriptor<PantryItem>()).isEmpty)
    }

    func testAmountTextShowsPieces() {
        XCTAssertEqual(ShoppingPlanner.amountText(grams: 500, gramsPerPiece: nil), "500 г")
        XCTAssertEqual(ShoppingPlanner.amountText(grams: 500, gramsPerPiece: 60), "500 г · ≈ 9 шт")
    }
}
