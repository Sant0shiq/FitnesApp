import XCTest
@testable import FitnessApp

final class NormAdjustmentAdvisorTests: XCTestCase {
    private let calendar = Calendar.current
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
    private let goals = NutritionGoals(calories: 2200, protein: 180, fat: 70, carbs: 220)

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }

    /// Ежедневные взвешивания за 21 день с постоянным недельным темпом.
    private func weights(weeklyChange: Double, start: Double = 90) -> [DailyWeight] {
        (0...20).map { i in
            let offset = i - 20
            return DailyWeight(day: day(offset), weight: start + weeklyChange * Double(i) / 7)
        }
    }

    private func meals(kcal: Double, days: Int = 14) -> [(date: Date, kcal: Double)] {
        (1...days).map { (date: day(-$0).addingTimeInterval(13 * 3600), kcal: kcal) }
    }

    private func suggest(_ daily: [DailyWeight], _ meals: [(date: Date, kcal: Double)], goal: BodyGoal? = .lose) -> NormSuggestion? {
        NormAdjustmentAdvisor.suggestion(daily: daily, meals: meals, goals: goals, bodyGoal: goal,
                                         paceMin: 0.4, paceMax: 0.7, now: now)
    }

    func testStalledLossLowersNorm() throws {
        let s = try XCTUnwrap(suggest(weights(weeklyChange: -0.1), meals(kcal: 2250)))
        XCTAssertEqual(s.suggested.calories, 2050)
        XCTAssertEqual(s.suggested.protein, 180)
        XCTAssertEqual(s.suggested.carbs, 220 - 37)
        XCTAssertEqual(s.delta, -150)
        XCTAssertTrue(s.title.contains("снизить"))
    }

    func testTooFastLossRaisesNorm() throws {
        let s = try XCTUnwrap(suggest(weights(weeklyChange: -1.0), meals(kcal: 2150)))
        XCTAssertEqual(s.suggested.calories, 2350)
        XCTAssertTrue(s.title.contains("поднять"))
    }

    func testOnTrackGivesNothing() {
        XCTAssertNil(suggest(weights(weeklyChange: -0.5), meals(kcal: 2200)))
    }

    func testNoHintWhenNormWasNotFollowed() {
        XCTAssertNil(suggest(weights(weeklyChange: 0.2), meals(kcal: 2800)))
    }

    func testNoHintWithFewLoggedDays() {
        XCTAssertNil(suggest(weights(weeklyChange: -0.1), meals(kcal: 2200, days: 6)))
    }

    func testIncompleteDaysAreIgnored() {
        XCTAssertNil(suggest(weights(weeklyChange: -0.1), meals(kcal: 300)))
    }

    func testNoHintWithShortWeightHistory() {
        let short = Array(weights(weeklyChange: -0.1).suffix(7))
        XCTAssertNil(suggest(short, meals(kcal: 2200)))
    }

    func testMaintainAndGainGoals() throws {
        XCTAssertNil(suggest(weights(weeklyChange: 0.1), meals(kcal: 2200), goal: .maintain))
        let up = try XCTUnwrap(suggest(weights(weeklyChange: 0.5), meals(kcal: 2200), goal: .maintain))
        XCTAssertEqual(up.delta, -150)
        let gain = try XCTUnwrap(suggest(weights(weeklyChange: 0.0), meals(kcal: 2200), goal: .gain))
        XCTAssertEqual(gain.delta, 150)
    }

    func testNeverSuggestsBelowMinimum() {
        let low = NutritionGoals(calories: 1300, protein: 120, fat: 40, carbs: 100)
        XCTAssertNil(NormAdjustmentAdvisor.suggestion(
            daily: weights(weeklyChange: 0), meals: meals(kcal: 1300), goals: low,
            bodyGoal: .lose, paceMin: 0.4, paceMax: 0.7, now: now))
    }
}
