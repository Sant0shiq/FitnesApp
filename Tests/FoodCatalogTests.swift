import XCTest
import SwiftData
@testable import FitnessApp

/// Встроенная база продуктов: уникальность, правдоподобность значений, дополнение старой базы.
@MainActor
final class FoodCatalogTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    func testNamesAreUnique() {
        let names = FoodSeeder.items.map(\.name)
        let duplicates = Dictionary(grouping: names, by: { $0.lowercased() }).filter { $0.value.count > 1 }.keys
        XCTAssertTrue(duplicates.isEmpty, "Повторяются: \(duplicates.sorted())")
    }

    func testCatalogContainsCommonSnacks() {
        let names = Set(FoodSeeder.items.map(\.name))
        XCTAssertTrue(names.contains("Сникерс (батончик)"))
        XCTAssertTrue(names.contains("Кока-кола"))
        XCTAssertGreaterThanOrEqual(FoodSeeder.items.count, 750)
    }

    /// Калории должны примерно сходиться с БЖУ (4/9/4 ккал на грамм). Алкоголь и клетчатка дают
    /// расхождение, поэтому допуск широкий: тест ловит опечатки вроде лишнего нуля, а не округления.
    func testValuesArePlausible() {
        for item in FoodSeeder.items {
            XCTAssertTrue((0...900).contains(item.kcal), item.name)
            XCTAssertLessThanOrEqual(item.protein + item.fat + item.carbs, 100.5, item.name)
            XCTAssertTrue([item.protein, item.fat, item.carbs].allSatisfy { $0 >= 0 }, item.name)
            if let piece = item.gramsPerPiece {
                XCTAssertTrue((1...1000).contains(piece), item.name)
            }
            let fromMacros = item.protein * 4 + item.fat * 9 + item.carbs * 4
            // Калории вина почти целиком из алкоголя (7 ккал/г), БЖУ их не объясняют.
            if item.kcal >= 50, !item.name.hasPrefix("Вино") {
                XCTAssertEqual(fromMacros / item.kcal, 1, accuracy: 0.3, "\(item.name): \(fromMacros) против \(item.kcal)")
            }
        }
    }

    func testCatalogCoversFishLegumesAndUzbekDishes() {
        let names = Set(FoodSeeder.items.map(\.name))
        for name in ["Лосось (сырой)", "Чечевица красная (сухая)", "Нарын (примерно)", "Хумус", "Протеин сывороточный (сухой)"] {
            XCTAssertTrue(names.contains(name), name)
        }
    }

    func testSnickersBarIsAboutTwoHundredFortyKcal() throws {
        let snickers = try XCTUnwrap(FoodSeeder.items.first { $0.name == "Сникерс (батончик)" })
        let piece = try XCTUnwrap(snickers.gramsPerPiece)
        XCTAssertEqual(snickers.kcal * piece / 100, 244, accuracy: 5)
    }

    func testSeedingAddsOnlyMissingFoodsAndKeepsUserData() throws {
        let context = try makeContext()
        // Старая база: один встроенный продукт уже есть и был изменён пользователем, плюс свой продукт.
        let rice = Food(name: "Рис белый (сухой)", category: "Крупы и гарниры",
                        kcalPer100g: 350, proteinPer100g: 7, fatPer100g: 1, carbsPer100g: 78)
        let custom = Food(name: "Мамин плов", category: "Готовые блюда",
                          kcalPer100g: 200, proteinPer100g: 6, fatPer100g: 9, carbsPer100g: 24, isCustom: true)
        context.insert(rice)
        context.insert(custom)
        try context.save()

        FoodSeeder.seedIfNeeded(in: context)
        FoodSeeder.seedIfNeeded(in: context)

        let foods = try context.fetch(FetchDescriptor<Food>())
        XCTAssertEqual(foods.count, FoodSeeder.items.count + 1)
        XCTAssertEqual(foods.filter { $0.name == "Рис белый (сухой)" }.count, 1)
        XCTAssertEqual(rice.kcalPer100g, 350, "Правка пользователя не затирается")
        XCTAssertTrue(foods.contains { $0.name == "Мамин плов" && $0.isCustom })
    }
}
