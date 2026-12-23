import XCTest
@testable import FitnessApp

final class ProgressionTipTests: XCTestCase {
    private func previous(weight: Double, reps: [Int], targetSets: Int = 3, repMax: Int = 12) -> PreviousResult {
        PreviousResult(
            date: .now,
            sets: reps.enumerated().map { SetSnapshot(setNumber: $0.offset + 1, weight: weight, reps: $0.element, rir: nil) },
            targetSets: targetSets,
            repMax: repMax
        )
    }

    private func tip(_ p: PreviousResult, group: String = "Грудь") -> String? {
        ProgressionAdvisor.tip(for: p, repMin: 8, muscleGroup: group, unit: "кг")
    }

    func testTopReachedSuggestsHeavierWeightAtLowerReps() throws {
        let text = try XCTUnwrap(tip(previous(weight: 100, reps: [12, 12, 12])))
        XCTAssertTrue(text.contains("102"), text)
        XCTAssertTrue(text.hasSuffix("× 8"), text)
    }

    func testLegsGetBiggerStep() throws {
        let text = try XCTUnwrap(tip(previous(weight: 100, reps: [12, 12, 12]), group: "Ноги"))
        XCTAssertTrue(text.contains("105 кг"), text)
    }

    func testLightWeightsGetSmallStep() throws {
        let text = try XCTUnwrap(tip(previous(weight: 12, reps: [12, 12, 12]), group: "Руки"))
        XCTAssertTrue(text.contains("13 кг"), text)
    }

    func testInRangeKeepsWeightAndAddsReps() throws {
        let text = try XCTUnwrap(tip(previous(weight: 100, reps: [10, 9, 9])))
        XCTAssertTrue(text.hasPrefix("Оставь 100 кг"), text)
        XCTAssertTrue(text.contains("12"), text)
    }

    func testBelowRangeKeepsWeight() throws {
        let text = try XCTUnwrap(tip(previous(weight: 100, reps: [8, 7, 6])))
        XCTAssertTrue(text.contains("добери до 8–12"), text)
    }

    func testMissingSetsIsNotTop() throws {
        let text = try XCTUnwrap(tip(previous(weight: 100, reps: [12, 12])))
        XCTAssertTrue(text.hasPrefix("Оставь"), text)
    }

    func testBodyweight() throws {
        XCTAssertTrue(try XCTUnwrap(tip(previous(weight: 0, reps: [12, 12, 12]))).contains("отягощение"))
        XCTAssertTrue(try XCTUnwrap(tip(previous(weight: 0, reps: [10, 8, 8]))).contains("12 повторений"))
    }

    func testStepRules() {
        XCTAssertEqual(ProgressionAdvisor.weightStep(topWeight: 60, muscleGroup: "Спина"), 2.5)
        XCTAssertEqual(ProgressionAdvisor.weightStep(topWeight: 140, muscleGroup: "Ноги"), 5)
        XCTAssertEqual(ProgressionAdvisor.weightStep(topWeight: 10, muscleGroup: "Ноги"), 1)
    }
}
