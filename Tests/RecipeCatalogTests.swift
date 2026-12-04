import XCTest
@testable import FitnessApp

/// Каталог рецептов: уникальность, фильтры, пересчёт на порции, запись в дневник.
@MainActor
final class RecipeCatalogTests: XCTestCase {
    func testIdsAndTitlesAreUniqueAndValuesSane() {
        let all = RecipeCatalog.all
        XCTAssertGreaterThanOrEqual(all.count, 30)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(Set(all.map(\.title)).count, all.count)
        for recipe in all {
            XCTAssertFalse(recipe.mealTypes.isEmpty, recipe.id)
            XCTAssertFalse(recipe.ingredients.isEmpty, recipe.id)
            XCTAssertFalse(recipe.steps.isEmpty, recipe.id)
            XCTAssertGreaterThan(recipe.servingGrams, 0, recipe.id)
            // Калории примерно сходятся с БЖУ (4/9/4), допуск 25%.
            let estimate = recipe.protein * 4 + recipe.fat * 9 + recipe.carbs * 4
            XCTAssertEqual(recipe.kcal, estimate, accuracy: recipe.kcal * 0.25, recipe.id)
        }
    }

    func testEveryMealTypeHasRecipes() {
        for type in MealType.allCases {
            XCTAssertFalse(RecipeCatalog.filtered(mealType: type, range: nil, query: "").isEmpty, type.title)
        }
    }

    func testFiltersCombine() {
        let result = RecipeCatalog.filtered(mealType: .breakfast, range: .upTo300, query: "")
        XCTAssertTrue(result.allSatisfy { $0.mealTypes.contains(.breakfast) && $0.kcal < 300 })
        XCTAssertTrue(RecipeCatalog.filtered(mealType: nil, range: nil, query: "zzzz").isEmpty)
        XCTAssertEqual(RecipeCatalog.filtered(mealType: nil, range: nil, query: "  ").count, RecipeCatalog.all.count)
    }

    func testQueryMatchesTitleAndIngredients() {
        let omelet = RecipeCatalog.filtered(mealType: nil, range: nil, query: "омлет")
        XCTAssertTrue(omelet.contains { $0.id == "omelet-veg" })
        let eggs = RecipeCatalog.filtered(mealType: nil, range: nil, query: "яйц")
        XCTAssertTrue(eggs.contains { $0.id == "omelet-veg" })
    }

    func testCalorieRanges() {
        XCTAssertTrue(RecipeCalorieRange.upTo300.contains(299))
        XCTAssertFalse(RecipeCalorieRange.upTo300.contains(300))
        XCTAssertTrue(RecipeCalorieRange.from300to500.contains(300))
        XCTAssertTrue(RecipeCalorieRange.over700.contains(700))
    }

    func testEntryScalesByServings() throws {
        let recipe = try XCTUnwrap(RecipeCatalog.all.first)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let entry = RecipeCatalog.entry(for: recipe, servings: 1.5, day: now, mealType: .dinner, now: now)
        XCTAssertEqual(entry.name, recipe.title)
        XCTAssertEqual(entry.mealType, .dinner)
        XCTAssertEqual(entry.date, now)
        XCTAssertEqual(entry.grams, (recipe.servingGrams * 1.5).rounded())
        XCTAssertEqual(entry.kcal, recipe.kcal * 1.5, accuracy: 0.01)
        XCTAssertEqual(entry.protein, recipe.protein * 1.5, accuracy: 0.01)
    }
}
