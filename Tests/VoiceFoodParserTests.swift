import XCTest
@testable import FitnessApp

/// Разбор голосовой фразы о еде: части, количества, единицы, совпадение с базой.
final class VoiceFoodParserTests: XCTestCase {
    private let foods: [VoiceFoodRef] = [
        VoiceFoodRef(name: "Гречка варёная"),
        VoiceFoodRef(name: "Гречка с мясом (примерно)", category: "Готовые блюда"),
        VoiceFoodRef(name: "Яйцо варёное", gramsPerPiece: 55),
        VoiceFoodRef(name: "Кофе растворимый без сахара", category: "Напитки"),
        VoiceFoodRef(name: "Кофе растворимый с молоком и сахаром", category: "Напитки"),
        VoiceFoodRef(name: "Банан", gramsPerPiece: 120),
        VoiceFoodRef(name: "Куриная грудка варёная"),
        VoiceFoodRef(name: "Плов узбекский (примерно)", category: "Готовые блюда")
    ]

    func testSegmentsKeepCoffeeWithMilkAndSugarTogether() {
        XCTAssertEqual(VoiceFoodParser.segments("Два яйца, банан и кофе с молоком и сахаром"),
                       ["два яйца", "банан", "кофе с молоком и сахаром"])
        XCTAssertEqual(VoiceFoodParser.segments("0,2 кг курицы, 1.5 банана"), ["0.2 кг курицы", "1.5 банана"])
    }

    func testGramsPiecesAndWordNumbers() {
        let items = VoiceFoodParser.parse("Съел 150 грамм гречки, два яйца и полтора банана", foods: foods)
        XCTAssertEqual(items.map(\.foodName), ["Гречка варёная", "Яйцо варёное", "Банан"])
        XCTAssertEqual(items.map(\.grams), [150, 110, 180])
        XCTAssertEqual(items.prefix(2).map(\.amountText), ["150 г", "2 шт"])
    }

    func testDrinkWithoutNumberUsesCatalogPortionOrFallback() {
        let items = VoiceFoodParser.parse("чашка кофе с молоком и сахаром", foods: foods)
        XCTAssertEqual(items.first?.foodName, "Кофе растворимый с молоком и сахаром")
        XCTAssertEqual(items.first?.amountText, "1 чаш.")
        XCTAssertGreaterThan(items.first?.grams ?? 0, 100)
    }

    func testReadyMealDefaultsToPortionAndKilograms() {
        let plov = VoiceFoodParser.parse("тарелка плова", foods: foods).first
        XCTAssertEqual(plov?.foodName, "Плов узбекский (примерно)")
        XCTAssertEqual(plov?.amountText, "1 порц.")
        let chicken = VoiceFoodParser.parse("0,2 кг куриной грудки", foods: foods).first
        XCTAssertEqual(chicken?.foodName, "Куриная грудка варёная")
        XCTAssertEqual(chicken?.grams, 200)
    }

    func testUnknownFoodIsKeptForReview() {
        let items = VoiceFoodParser.parse("200 г пельменей", foods: foods)
        XCTAssertEqual(items.count, 1)
        XCTAssertNil(items.first?.foodName)
        XCTAssertEqual(items.first?.grams, 200)
        XCTAssertTrue(VoiceFoodParser.parse("я съел", foods: foods).isEmpty)
    }
}
