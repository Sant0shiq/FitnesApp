import XCTest
@testable import FitnessApp

/// Кольцо дня на главной: доли БЖУ и остаток калорий.
final class DayRingMathTests: XCTestCase {
    func testFractionsUseGoalAsBase() {
        // 100 г белка = 400 ккал, 50 г жира = 450 ккал, 100 г углеводов = 400 ккал; цель 2500.
        let f = DayRingMath.fractions(protein: 100, fat: 50, carbs: 100, goalKcal: 2500)
        XCTAssertEqual(f[0], 0.16, accuracy: 0.0001)
        XCTAssertEqual(f[1], 0.18, accuracy: 0.0001)
        XCTAssertEqual(f[2], 0.16, accuracy: 0.0001)
    }

    func testFractionsNeverExceedFullRing() {
        // 3000 ккал при цели 2000: кольцо должно быть ровно полным.
        let f = DayRingMath.fractions(protein: 250, fat: 100, carbs: 275, goalKcal: 2000)
        XCTAssertEqual(f.reduce(0, +), 1, accuracy: 0.0001)
    }

    func testEmptyDayAndBadInput() {
        XCTAssertEqual(DayRingMath.fractions(protein: 0, fat: 0, carbs: 0, goalKcal: 2000), [0, 0, 0])
        XCTAssertEqual(DayRingMath.fractions(protein: -5, fat: 0, carbs: 0, goalKcal: 0), [0, 0, 0])
        // Цель 0 не должна давать деление на ноль.
        XCTAssertEqual(DayRingMath.fractions(protein: 10, fat: 0, carbs: 0, goalKcal: 0).reduce(0, +), 1, accuracy: 0.0001)
    }

    func testRemaining() {
        XCTAssertEqual(DayRingMath.remaining(eatenKcal: 1420, goalKcal: 2300), 880)
        XCTAssertEqual(DayRingMath.remaining(eatenKcal: 2450.4, goalKcal: 2300), -150)
    }
}
