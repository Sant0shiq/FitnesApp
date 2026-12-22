import XCTest
import SwiftData
@testable import FitnessApp

/// Быстрый ввод текущего подхода: шаг веса и «как в прошлый раз».
@MainActor
final class SetQuickEntryTests: XCTestCase {
    private let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
        ProgramExercise(key: "bench_press", sets: 3, repMin: 5, repMax: 8),
        ProgramExercise(key: "biceps", sets: 2, repMin: 10, repMax: 15)
    ])

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func startWorkout(_ context: ModelContext) throws -> Workout {
        try WorkoutService.startWorkout(program: program, in: context)
    }

    // MARK: - steppedWeight

    func testSteppedWeightFromCurrent() {
        XCTAssertEqual(WorkoutService.steppedWeight(current: 100, fallback: nil, step: 2.5), 102.5)
        XCTAssertEqual(WorkoutService.steppedWeight(current: 100, fallback: nil, step: -2.5), 97.5)
    }

    func testSteppedWeightNeverNegative() {
        XCTAssertEqual(WorkoutService.steppedWeight(current: 1, fallback: nil, step: -2.5), 0)
    }

    func testSteppedWeightFromFallback() {
        XCTAssertEqual(WorkoutService.steppedWeight(current: 0, fallback: 80, step: 2.5), 80)
        XCTAssertEqual(WorkoutService.steppedWeight(current: 0, fallback: 80, step: -2.5), 77.5)
    }

    func testSteppedWeightWithoutAnyBase() {
        XCTAssertEqual(WorkoutService.steppedWeight(current: 0, fallback: nil, step: 2.5), 2.5)
        XCTAssertEqual(WorkoutService.steppedWeight(current: 0, fallback: nil, step: -2.5), 0)
    }

    // MARK: - currentSet

    func testCurrentSetIsFirstThenNextAfterCompletion() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)
        let sets = item.orderedSets

        XCTAssertEqual(WorkoutService.currentSet(of: item)?.setNumber, sets[0].setNumber)

        sets[0].reps = 8
        try WorkoutService.toggleCompleted(sets[0], in: context)

        XCTAssertEqual(WorkoutService.currentSet(of: item)?.setNumber, sets[1].setNumber)
    }

    func testCurrentSetIsNilAfterFinish() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)

        try WorkoutService.finish(workout, in: context)

        XCTAssertNil(WorkoutService.currentSet(of: item))
    }

    // MARK: - fill / adjustWeight

    func testFillCopiesWeightAndRepsOnly() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let set = try XCTUnwrap(workout.orderedExercises.first?.orderedSets.first)

        WorkoutService.fill(set, from: SetSnapshot(setNumber: 1, weight: 82.5, reps: 7, rir: 2))

        XCTAssertEqual(set.weight, 82.5)
        XCTAssertEqual(set.reps, 7)
        XCTAssertNil(set.rir)
        XCTAssertFalse(set.isCompleted)
    }

    func testAdjustWeightChangesOnlyGivenSet() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let sets = try XCTUnwrap(workout.orderedExercises.first?.orderedSets)
        sets[0].weight = 50
        sets[1].weight = 50

        WorkoutService.adjustWeight(of: sets[0], by: WorkoutService.weightStep, fallback: nil)

        XCTAssertEqual(sets[0].weight, 52.5)
        XCTAssertEqual(sets[1].weight, 50)
    }
}
