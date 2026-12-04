import XCTest
@testable import FitnessApp

/// Процент жира по формуле ВМС США.
final class BodyFatEstimatorTests: XCTestCase {
    func testMaleReferenceValue() throws {
        // Рост 190, шея 42, талия 100 → около 22%.
        let value = try BodyFatEstimator.percent(sex: .male, heightCm: 190, neckCm: 42, waistCm: 100, hipsCm: nil)
        XCTAssertEqual(value, 22.2, accuracy: 0.3)
        XCTAssertEqual(BodyFatEstimator.category(percent: value, sex: .male), "средний")
    }

    func testFemaleNeedsHipsAndGivesReasonableValue() throws {
        XCTAssertThrowsError(try BodyFatEstimator.percent(sex: .female, heightCm: 165, neckCm: 33, waistCm: 75, hipsCm: nil)) {
            XCTAssertEqual($0 as? BodyFatEstimator.Failure, .hipsRequired)
        }
        let value = try BodyFatEstimator.percent(sex: .female, heightCm: 165, neckCm: 33, waistCm: 75, hipsCm: 100)
        XCTAssertEqual(value, 30, accuracy: 3)
    }

    func testValidation() {
        XCTAssertThrowsError(try BodyFatEstimator.percent(sex: .male, heightCm: 90, neckCm: 40, waistCm: 90, hipsCm: nil))
        XCTAssertThrowsError(try BodyFatEstimator.percent(sex: .male, heightCm: 180, neckCm: 45, waistCm: 44, hipsCm: nil)) {
            XCTAssertEqual($0 as? BodyFatEstimator.Failure, .waistTooSmall)
        }
    }

    func testMoreWaistMeansMoreFatAndClamp() throws {
        let a = try BodyFatEstimator.percent(sex: .male, heightCm: 180, neckCm: 40, waistCm: 85, hipsCm: nil)
        let b = try BodyFatEstimator.percent(sex: .male, heightCm: 180, neckCm: 40, waistCm: 95, hipsCm: nil)
        XCTAssertGreaterThan(b, a)
        let tiny = try BodyFatEstimator.percent(sex: .male, heightCm: 200, neckCm: 45, waistCm: 50, hipsCm: nil)
        XCTAssertEqual(tiny, 2)
    }

    func testMasses() {
        let m = BodyFatEstimator.masses(weightKg: 100, percent: 20)
        XCTAssertEqual(m.fat, 20, accuracy: 0.001)
        XCTAssertEqual(m.lean, 80, accuracy: 0.001)
    }
}
