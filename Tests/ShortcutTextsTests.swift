import XCTest
@testable import FitnessApp

/// Ответы команд Siri: вода, остаток калорий, вопрос перед записью веса.
final class ShortcutTextsTests: XCTestCase {
    func testWater() {
        let text = ShortcutTexts.water(today: 1250, goal: 3000)
        XCTAssertTrue(text.hasPrefix("Записано. Сегодня "))
        XCTAssertTrue(text.hasSuffix(" мл воды."))
    }

    func testCaloriesLeftAndOver() {
        XCTAssertTrue(ShortcutTexts.caloriesLeft(eaten: 1500, goal: 2500).contains("осталось"))
        XCTAssertTrue(ShortcutTexts.caloriesLeft(eaten: 2800, goal: 2500).contains("больше нормы"))
    }

    func testWeightQuestionMentionsReplace() {
        XCTAssertTrue(ShortcutTexts.weightQuestion(new: 101, existing: 102).hasPrefix("Сегодня уже записано"))
        XCTAssertTrue(ShortcutTexts.weightQuestion(new: 101, existing: nil).hasPrefix("Записать вес"))
    }
}
