import XCTest
import SwiftData
@testable import FitnessApp

/// Порции готовых блюд: обычная порция, кнопки быстрого выбора, приблизительность.
@MainActor
final class FoodPortionsTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// Продукт из встроенной базы по названию, добавленный в контекст.
    private func seeded(_ name: String, in context: ModelContext) throws -> Food {
        let item = try XCTUnwrap(FoodSeeder.items.first { $0.name == name })
        let food = Food(
            name: item.name,
            category: item.category,
            kcalPer100g: item.kcal,
            proteinPer100g: item.protein,
            fatPer100g: item.fat,
            carbsPer100g: item.carbs,
            gramsPerPiece: item.gramsPerPiece
        )
        context.insert(food)
        return food
    }

    private func model(_ food: Food) -> FoodPortionViewModel {
        FoodPortionViewModel(food: food, day: .now, mealType: .lunch)
    }

    // MARK: - Справочник порций

    func testEverySeededReadyMealHasItsOwnPreset() {
        let meals = FoodSeeder.items.filter { $0.category == FoodPortions.readyMealCategory }
        XCTAssertFalse(meals.isEmpty)
        for meal in meals {
            // Своя порция: из справочника, из базы продуктов или вес штуки (беляш, самса).
            let own = FoodPortions.presets[meal.name] ?? FoodPortions.catalogPresets[meal.name]
            XCTAssertTrue(own != nil || (meal.gramsPerPiece ?? 0) > 0, "Нет порции для «\(meal.name)»")
        }
        for name in FoodPortions.presets.keys {
            XCTAssertTrue(meals.contains { $0.name == name }, "Порция для неизвестного блюда «\(name)»")
        }
    }

    func testPresetLookupRules() {
        let category = FoodPortions.readyMealCategory
        XCTAssertEqual(
            FoodPortions.preset(name: "Плов узбекский (примерно)", category: category, gramsPerPiece: nil),
            PortionPreset(unit: .portion, grams: 300)
        )
        XCTAssertEqual(
            FoodPortions.preset(name: "Манты с мясом (примерно)", category: category, gramsPerPiece: nil),
            PortionPreset(unit: .piece, grams: 45, defaultCount: 5)
        )
        // Своё или переименованное готовое блюдо — порция по умолчанию.
        XCTAssertEqual(
            FoodPortions.preset(name: "Мамин плов", category: category, gramsPerPiece: nil),
            PortionPreset(unit: .portion, grams: FoodPortions.defaultPortionGrams)
        )
        // Обычный продукт и продукт со своим весом штуки порций не получают.
        XCTAssertNil(FoodPortions.preset(name: "Рис белый (сухой)", category: "Крупы и гарниры", gramsPerPiece: nil))
        XCTAssertNil(FoodPortions.preset(name: "Самса домашняя", category: category, gramsPerPiece: 120))
    }

    func testPortionTitles() {
        let portion = PortionPreset(unit: .portion, grams: 300)
        XCTAssertEqual(portion.quickCounts.map { portion.title(count: $0) },
                       ["½ порции", "1 порция", "\(Fmt.compact(1.5)) порции", "2 порции"])
        let piece = PortionPreset(unit: .piece, grams: 45, defaultCount: 5)
        XCTAssertEqual(piece.title(count: 3), "3 шт")
        XCTAssertEqual(piece.defaultGrams, 225)
    }

    // MARK: - Экран порции

    func testPlovStartsWithOnePortionAndOffersPortionButtons() throws {
        let context = try makeContext()
        let plov = try seeded("Плов узбекский (примерно)", in: context)
        let viewModel = model(plov)

        XCTAssertEqual(viewModel.grams, 300)
        XCTAssertEqual(viewModel.quickAmounts.map(\.grams), [150, 300, 450, 600, 100])
        XCTAssertEqual(viewModel.quickAmounts.first?.title, "½ порции")
        XCTAssertEqual(viewModel.nutrition.kcal, 540, accuracy: 0.001)
        XCTAssertNotNil(viewModel.approximationNote)
        XCTAssertNotNil(viewModel.piecesHint)
    }

    func testMantyUsePiecesAndDefaultCount() throws {
        let context = try makeContext()
        let viewModel = model(try seeded("Манты с мясом (примерно)", in: context))

        XCTAssertEqual(viewModel.grams, 225)
        XCTAssertEqual(viewModel.quickAmounts.map(\.grams), [45, 90, 135, 180, 225, 270, 100])
        XCTAssertEqual(viewModel.quickAmounts.map(\.title).first, "1 шт")
    }

    func testLastUsedGramsWinOverPreset() throws {
        let context = try makeContext()
        let plov = try seeded("Плов узбекский (примерно)", in: context)
        plov.lastGrams = 250

        XCTAssertEqual(model(plov).grams, 250)
    }

    func testOrdinaryFoodKeepsGramButtonsAndHasNoApproximationNote() throws {
        let context = try makeContext()
        let viewModel = model(try seeded("Рис белый (сухой)", in: context))

        XCTAssertEqual(viewModel.grams, 100)
        XCTAssertEqual(viewModel.quickAmounts.map(\.grams), [50, 100, 150, 200, 250, 300])
        XCTAssertNil(viewModel.approximationNote)
        XCTAssertNil(viewModel.piecesHint)
    }

    func testFoodWithPieceWeightKeepsPieceButtons() throws {
        let context = try makeContext()
        let viewModel = model(try seeded("Яйцо куриное", in: context))

        XCTAssertEqual(viewModel.grams, 55)
        XCTAssertEqual(viewModel.quickAmounts.map(\.grams), [55, 110, 165, 220, 100])
    }

    func testSavingPortionCreatesOneEntryAndRemembersGrams() throws {
        let context = try makeContext()
        let plov = try seeded("Плов узбекский (примерно)", in: context)
        let viewModel = model(plov)

        XCTAssertTrue(viewModel.save(in: context))

        let entries = try context.fetch(FetchDescriptor<MealEntry>())
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.grams, 300)
        XCTAssertEqual(plov.lastGrams, 300)
    }

    // MARK: - База декабря 2026

    func testCatalogNamesAreUnique() {
        let names = FoodSeeder.items.map(\.name)
        XCTAssertEqual(names.count, Set(names).count, "Повторяющиеся названия в базе")
        XCTAssertGreaterThan(names.count, 350)
    }

    func testCatalogValuesAreSane() {
        for item in FoodSeeder.items {
            XCTAssertTrue((0...950).contains(item.kcal), "\(item.name): ккал")
            for value in [item.protein, item.fat, item.carbs] {
                XCTAssertTrue((0...100).contains(value), "\(item.name): БЖУ")
            }
            if let portion = item.portion {
                XCTAssertGreaterThan(portion.grams, 0, item.name)
                XCTAssertNil(item.gramsPerPiece, "\(item.name): и штука, и порция")
            }
        }
    }

    func testInstantCoffeeIsServedByTheCup() throws {
        let context = try makeContext()
        let coffee = try seeded("Кофе растворимый с сахаром (1 ч. л.)", in: context)
        let viewModel = model(coffee)
        XCTAssertEqual(viewModel.gramsText, "200")
        XCTAssertEqual(viewModel.quickAmounts.map(\.title), ["1 чашка", "2 чашки", "3 чашки", "100 г"])
        XCTAssertNil(viewModel.approximationNote)
    }

    func testSoupIsServedByTheBowl() {
        let preset = FoodPortions.preset(name: "Кукси (примерно)", category: FoodPortions.readyMealCategory, gramsPerPiece: nil)
        XCTAssertEqual(preset, PortionPreset(unit: .bowl, grams: 400))
        XCTAssertEqual(preset?.title(count: 0.5), "½ косы")
        XCTAssertEqual(preset?.title(count: 1), "1 коса")
        XCTAssertEqual(preset?.unitDescription, "1 коса ≈ 400 г")
    }

    func testEarlierDrinksGetPortions() {
        XCTAssertEqual(
            FoodPortions.preset(name: "Чай с сахаром (примерно)", category: "Напитки", gramsPerPiece: nil),
            PortionPreset(unit: .piala, grams: 150)
        )
    }
}
