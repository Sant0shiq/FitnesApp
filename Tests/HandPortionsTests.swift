import XCTest
@testable import FitnessApp

final class HandPortionsTests: XCTestCase {
    private func amount(_ name: String, _ category: String, piece: Double? = nil) -> HandAmount? {
        HandPortions.amount(name: name, category: category, gramsPerPiece: piece)
    }

    func testMeatIsPalm() {
        XCTAssertEqual(amount("Куриная грудка (сырая)", "Мясо и рыба"), HandAmount(portion: .palm, grams: 100))
    }

    func testCookedAndDryGrains() {
        XCTAssertEqual(amount("Гречка варёная", "Крупы и гарниры")?.grams, 150)
        XCTAssertEqual(amount("Гречка (сухая)", "Крупы и гарниры")?.grams, 50)
        XCTAssertEqual(amount("Гречка (сухая)", "Крупы и гарниры")?.portion, .fist)
    }

    func testNutsAndFats() {
        XCTAssertEqual(amount("Миндаль", "Другое")?.portion, .handful)
        XCTAssertEqual(amount("Масло сливочное 82,5%", "Молочные и яйца"), HandAmount(portion: .thumb, grams: 10))
        XCTAssertEqual(amount("Арахисовая паста без сахара", "Сладости и снеки")?.portion, .thumb)
        XCTAssertEqual(amount("Майонез 67%", "Другое")?.grams, 15)
    }

    func testNoHandForPiecesReadyMealsDrinksAndMilk() {
        XCTAssertNil(amount("Яблоко", "Овощи и фрукты", piece: 180))
        XCTAssertNil(amount("Паста с морепродуктами (примерно)", FoodPortions.readyMealCategory))
        XCTAssertNil(amount("Сок апельсиновый", "Напитки"))
        XCTAssertNil(amount("Молоко 2,5%", "Молочные и яйца"))
        XCTAssertEqual(amount("Творог 5%", "Молочные и яйца")?.portion, .fist)
    }

    func testOptionsAndTitles() {
        let options = HandAmount(portion: .palm, grams: 100).options()
        XCTAssertEqual(options.map(\.title), ["1 ладонь", "2 ладони"])
        XCTAssertEqual(options.map(\.grams), [100, 200])
        XCTAssertEqual(HandPortion.fist.title(count: 2), "2 кулака")
    }

    func testCatalogCoverage() {
        // Мерка «по руке» есть хотя бы у трети базы — без неё кнопки бесполезны.
        let covered = FoodSeeder.items.filter {
            HandPortions.amount(name: $0.name, category: $0.category, gramsPerPiece: $0.gramsPerPiece) != nil
        }
        XCTAssertGreaterThan(covered.count, FoodSeeder.items.count / 3)
    }
}
