import XCTest
import SwiftData
@testable import FitnessApp

/// Готовое меню на неделю и закуп к нему.
@MainActor
final class WeeklyMenuPlannerTests: XCTestCase {
    private let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 9))!

    func testEveryCatalogRecipeHasGroceries() {
        for recipe in RecipeCatalog.all {
            let groceries = RecipeShopping.groceries(for: recipe.id)
            XCTAssertNotNil(groceries, recipe.id)
            XCTAssertFalse(groceries?.items.isEmpty ?? true, recipe.id)
            XCTAssertTrue(groceries?.items.allSatisfy { $0.grams > 0 } ?? false, recipe.id)
            XCTAssertGreaterThanOrEqual(groceries?.portions ?? 0, 1, recipe.id)
        }
        XCTAssertEqual(RecipeShopping.table.count, RecipeCatalog.all.count)
    }

    func testMenuHasSevenDaysWithAllMeals() {
        let menu = WeeklyMenuPlanner.make(goal: .lose, dayKcal: 2200, startDay: start)
        XCTAssertEqual(menu.days.count, 7)
        XCTAssertEqual(menu.startDay, Calendar.current.startOfDay(for: start))
        for day in menu.days {
            let types = Set(day.map(\.mealType))
            XCTAssertTrue(types.isSuperset(of: [.breakfast, .lunch, .dinner, .snack]))
            let lunch = day.first { $0.mealType == .lunch }?.recipeID
            let dinner = day.first { $0.mealType == .dinner }?.recipeID
            XCTAssertNotEqual(lunch, dinner)
            XCTAssertTrue(day.allSatisfy { $0.recipe != nil && (1...2).contains($0.servings) })
        }
    }

    func testDayCaloriesAreNearTheNorm() {
        for goal in BodyGoal.allCases {
            let menu = WeeklyMenuPlanner.make(goal: goal, dayKcal: 2200, startDay: start)
            for day in menu.days {
                let ratio = WeeklyMenuPlanner.kcal(day) / 2200
                XCTAssertTrue((0.75...1.25).contains(ratio), "\(goal) \(ratio)")
            }
        }
    }

    func testLoseGoalPrefersProteinDenseDishes() {
        func density(_ menu: WeeklyMenu) -> Double {
            let meals = menu.days.flatMap { $0 }
            return WeeklyMenuPlanner.protein(meals) * 4 / WeeklyMenuPlanner.kcal(meals)
        }
        let lose = WeeklyMenuPlanner.make(goal: .lose, dayKcal: 2200, startDay: start)
        let gain = WeeklyMenuPlanner.make(goal: .gain, dayKcal: 2200, startDay: start)
        XCTAssertGreaterThan(density(lose), density(gain))
        XCTAssertGreaterThan(density(lose), 0.25)
    }

    func testVariantGivesAnotherMenu() {
        let first = WeeklyMenuPlanner.make(goal: .maintain, dayKcal: 2200, startDay: start, variant: 0)
        let second = WeeklyMenuPlanner.make(goal: .maintain, dayKcal: 2200, startDay: start, variant: 1)
        XCTAssertNotEqual(first.days, second.days)
    }

    func testReplaceKeepsMealTypeAndChangesDish() {
        let menu = WeeklyMenuPlanner.make(goal: .lose, dayKcal: 2200, startDay: start)
        let before = menu.days[2][1]
        let after = WeeklyMenuPlanner.replace(in: menu, day: 2, index: 1, dayKcal: 2200).days[2][1]
        XCTAssertEqual(after.mealType, before.mealType)
        XCTAssertNotEqual(after.recipeID, before.recipeID)
        XCTAssertTrue(after.recipe?.mealTypes.contains(before.mealType) ?? false)
    }

    func testPotDishIsCookedWholeAndSingleDishScales() {
        let menu = WeeklyMenu(goalRaw: "lose", startDay: start, variant: 0, days: [
            [PlannedMeal(mealTypeRaw: "lunch", recipeID: "plov-light", servings: 2),
             PlannedMeal(mealTypeRaw: "dinner", recipeID: "chicken-rice", servings: 1.5)],
            [PlannedMeal(mealTypeRaw: "lunch", recipeID: "plov-light", servings: 1)],
        ])
        let needs = WeeklyMenuPlanner.needs(menu)
        // Плов: 3 порции из кастрюли на 5 → готовится один раз.
        XCTAssertEqual(needs.first { $0.name == "Куриное бедро без кожи" }?.grams, 500)
        // Курица с рисом: 180 г × 1,5.
        XCTAssertEqual(needs.first { $0.name == "Куриная грудка" }?.grams, 270)
        // Масло суммируется: 40 (плов) + 5 × 1,5.
        XCTAssertEqual(needs.first { $0.name == "Масло растительное" }?.grams, 48)
        let batch = WeeklyMenuPlanner.batchCooking(menu)
        XCTAssertEqual(batch.map(\.recipe.id), ["plov-light"])
        XCTAssertEqual(batch.first?.times, 1)
        XCTAssertTrue(WeeklyMenuPlanner.seasonings(menu).contains("зира"))
    }

    func testToBuySkipsAtHomeAndSubtractsPantry() {
        var menu = WeeklyMenu(goalRaw: "lose", startDay: start, variant: 0, days: [
            [PlannedMeal(mealTypeRaw: "dinner", recipeID: "chicken-rice", servings: 1)],
        ])
        menu.atHome = [ShoppingPlanner.key("Рис")]
        let pantry: [(name: String, grams: Double)] = [("Куриная грудка (сырая)", 100), ("Масло растительное", 50)]
        let list = WeeklyMenuPlanner.toBuy(menu, pantry: pantry)
        XCTAssertNil(list.first { $0.name == "Рис" })
        XCTAssertNil(list.first { $0.name == "Масло растительное" })
        XCTAssertEqual(list.first { $0.name == "Куриная грудка" }?.grams, 80)
        XCTAssertEqual(list.first { $0.name == "Овощная смесь" }?.grams, 150)
    }

    func testLooseKeyIgnoresCaseBracketsAndYo() {
        XCTAssertEqual(WeeklyMenuPlanner.looseKey("Куриная грудка (сырая)"), WeeklyMenuPlanner.looseKey("куриная  грудка"))
        XCTAssertEqual(WeeklyMenuPlanner.looseKey("Свёкла"), WeeklyMenuPlanner.looseKey("свекла"))
    }

    func testSaveAndLoadRoundTrip() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WeeklyMenuPlannerTests"))
        defaults.removePersistentDomain(forName: "WeeklyMenuPlannerTests")
        var menu = WeeklyMenuPlanner.make(goal: .gain, dayKcal: 2800, startDay: start)
        menu.atHome = ["рис"]
        WeeklyMenuPlanner.save(menu, defaults: defaults)
        XCTAssertEqual(WeeklyMenuPlanner.load(defaults: defaults), menu)
        WeeklyMenuPlanner.save(nil, defaults: defaults)
        XCTAssertNil(WeeklyMenuPlanner.load(defaults: defaults))
    }

    func testShoppingListReplacesOnlyMenuItems() throws {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        context.insert(ShoppingItem(name: "Хлеб", grams: 400, fromMenu: false))
        context.insert(ShoppingItem(name: "Старое из меню", grams: 100, fromMenu: true))
        try context.save()
        let menu = WeeklyMenu(goalRaw: "lose", startDay: start, variant: 0, days: [
            [PlannedMeal(mealTypeRaw: "snack", recipeID: "apple-peanut", servings: 1)],
        ])
        try ShoppingPlanner.replaceMenuItems(with: WeeklyMenuPlanner.toBuy(menu, pantry: []), in: context)
        let names = Set(try context.fetch(FetchDescriptor<ShoppingItem>()).map(\.name))
        XCTAssertEqual(names, ["Хлеб", "Яблоко", "Арахисовая паста"])
    }

    // MARK: - Свой выбор по дням

    func testManualWeekAddRemoveAndServings() {
        var menu = WeeklyMenuPlanner.empty(goal: .lose, startDay: start)
        XCTAssertEqual(menu.days.count, 7)
        XCTAssertTrue(menu.days.allSatisfy(\.isEmpty))
        XCTAssertTrue(WeeklyMenuPlanner.needs(menu).isEmpty)

        menu = WeeklyMenuPlanner.add(to: menu, day: 0, recipeID: "chicken-rice", mealType: .dinner)
        menu = WeeklyMenuPlanner.add(to: menu, day: 0, recipeID: "omelet-veg", mealType: .breakfast, servings: 2)
        menu = WeeklyMenuPlanner.add(to: menu, day: 0, recipeID: "нет-такого", mealType: .lunch)
        XCTAssertEqual(menu.days[0].map(\.recipeID), ["omelet-veg", "chicken-rice"], "Завтрак встаёт перед ужином, неизвестное блюдо не добавляется")
        XCTAssertEqual(menu.days[0][0].servings, 2)

        menu = WeeklyMenuPlanner.setServings(in: menu, day: 0, index: 1, servings: 10)
        XCTAssertEqual(menu.days[0][1].servings, 3)
        menu = WeeklyMenuPlanner.setServings(in: menu, day: 0, index: 1, servings: 0)
        XCTAssertEqual(menu.days[0][1].servings, 0.5)

        menu = WeeklyMenuPlanner.copyDay(in: menu, from: 0, to: 1)
        XCTAssertEqual(menu.days[1], menu.days[0])
        menu = WeeklyMenuPlanner.remove(from: menu, day: 0, index: 0)
        XCTAssertEqual(menu.days[0].map(\.recipeID), ["chicken-rice"])
        XCTAssertEqual(menu.days[1].count, 2)

        // Закуп считается и по своему выбору.
        XCTAssertEqual(WeeklyMenuPlanner.needs(menu).first { $0.name == "Яйца" }?.grams, 330)
    }
}
