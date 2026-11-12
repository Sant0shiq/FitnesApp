import XCTest
import SwiftData
@testable import FitnessApp

/// Свои упражнения, добавление и замена упражнения в идущей тренировке.
@MainActor
final class WorkoutExerciseEditingTests: XCTestCase {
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

    private func exercise(_ key: String, _ context: ModelContext) throws -> Exercise {
        try XCTUnwrap(WorkoutService.exercise(forKey: key, in: context))
    }

    private func assertThrows(_ expected: WorkoutEditError, _ action: () throws -> Void, line: UInt = #line) {
        XCTAssertThrowsError(try action(), line: line) { error in
            XCTAssertEqual(error as? WorkoutEditError, expected, line: line)
        }
    }

    // MARK: - Своё упражнение

    func testCreateExerciseTrimsNameAndGetsCustomKey() throws {
        let context = try makeContext()

        let created = try WorkoutService.createExercise(name: "  Жим в хаммере \n", muscleGroup: "Грудь", in: context)

        XCTAssertEqual(created.name, "Жим в хаммере")
        XCTAssertEqual(created.muscleGroup, "Грудь")
        XCTAssertEqual(created.unit, "кг")
        XCTAssertTrue(created.key.hasPrefix(WorkoutService.customKeyPrefix))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1)
    }

    func testCreateExerciseRejectsEmptyAndDuplicateNames() throws {
        let context = try makeContext()
        _ = try startWorkout(context)
        let before = try context.fetchCount(FetchDescriptor<Exercise>())

        assertThrows(.emptyName) {
            _ = try WorkoutService.createExercise(name: "   ", muscleGroup: "Грудь", in: context)
        }
        assertThrows(.duplicateName("Бицепс")) {
            _ = try WorkoutService.createExercise(name: "бицепс", muscleGroup: "Руки", in: context)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), before)
    }

    func testTwoCustomExercisesGetDifferentKeys() throws {
        let context = try makeContext()
        let first = try WorkoutService.createExercise(name: "Первое", muscleGroup: "Другое", in: context)
        let second = try WorkoutService.createExercise(name: "Второе", muscleGroup: "Другое", in: context)
        XCTAssertNotEqual(first.key, second.key)
    }

    // MARK: - Добавление в тренировку

    func testAddExerciseAppendsToEndWithEmptySets() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let custom = try WorkoutService.createExercise(name: "Жим в хаммере", muscleGroup: "Грудь", in: context)

        let item = try WorkoutService.addExercise(custom, to: workout, targetSets: 4, repMin: 6, repMax: 10, in: context)

        XCTAssertEqual(workout.orderedExercises.map(\.exerciseKey), ["bench_press", "biceps", custom.key])
        XCTAssertEqual(item.position, 2)
        XCTAssertEqual(item.exerciseName, "Жим в хаммере")
        XCTAssertEqual(item.targetText, "4 × 6–10")
        XCTAssertEqual(item.orderedSets.map(\.setNumber), [1, 2, 3, 4])
        XCTAssertTrue(item.orderedSets.allSatisfy { !$0.isCompleted && $0.weight == 0 && $0.reps == 0 })
        XCTAssertFalse(context.hasChanges)
    }

    func testAddExerciseRejectsDuplicateAndFinishedWorkout() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let biceps = try exercise("biceps", context)
        let triceps = try exercise("triceps", context)

        assertThrows(.alreadyInWorkout("Бицепс")) {
            _ = try WorkoutService.addExercise(biceps, to: workout, in: context)
        }
        XCTAssertEqual(workout.orderedExercises.count, 2)

        try WorkoutService.finish(workout, in: context)
        assertThrows(.workoutFinished) {
            _ = try WorkoutService.addExercise(triceps, to: workout, in: context)
        }
    }

    // MARK: - Замена

    func testReplaceKeepsPositionTargetAndSets() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)
        let replacement = try exercise("incline_db_press", context)

        try WorkoutService.replaceExercise(item, with: replacement, in: context)

        XCTAssertEqual(item.exerciseKey, "incline_db_press")
        XCTAssertEqual(item.exerciseName, replacement.name)
        XCTAssertEqual(item.muscleGroup, replacement.muscleGroup)
        XCTAssertEqual(item.position, 0)
        XCTAssertEqual(item.targetText, "3 × 5–8")
        XCTAssertEqual(item.orderedSets.count, 3)
        XCTAssertEqual(workout.orderedExercises.map(\.exerciseKey), ["incline_db_press", "biceps"])
        XCTAssertFalse(context.hasChanges)
    }

    func testReplaceIsRefusedWhenSetsAreEntered() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)
        let replacement = try exercise("incline_db_press", context)

        // Вес введён, но подход ещё не отмечен: это уже запись пользователя.
        item.orderedSets[0].weight = 100
        assertThrows(.hasEnteredSets) {
            try WorkoutService.replaceExercise(item, with: replacement, in: context)
        }
        XCTAssertEqual(item.exerciseKey, "bench_press")
        XCTAssertEqual(item.orderedSets[0].weight, 100)

        item.orderedSets[0].reps = 8
        try WorkoutService.toggleCompleted(item.orderedSets[0], in: context)
        assertThrows(.hasEnteredSets) {
            try WorkoutService.replaceExercise(item, with: replacement, in: context)
        }
        XCTAssertEqual(item.exerciseKey, "bench_press")
        XCTAssertEqual(item.completedSets.count, 1)
    }

    func testReplaceRejectsExerciseAlreadyInWorkoutAndFinishedWorkout() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)
        let biceps = try exercise("biceps", context)
        let triceps = try exercise("triceps", context)

        assertThrows(.alreadyInWorkout("Бицепс")) {
            try WorkoutService.replaceExercise(item, with: biceps, in: context)
        }
        XCTAssertEqual(item.exerciseKey, "bench_press")

        try WorkoutService.finish(workout, in: context)
        assertThrows(.workoutFinished) {
            try WorkoutService.replaceExercise(item, with: triceps, in: context)
        }
        XCTAssertEqual(item.exerciseKey, "bench_press")
    }

    func testReplaceWithSameExerciseDoesNothing() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)
        let same = try exercise("bench_press", context)
        item.orderedSets[0].weight = 100

        try WorkoutService.replaceExercise(item, with: same, in: context)

        XCTAssertEqual(item.exerciseKey, "bench_press")
        XCTAssertEqual(item.orderedSets[0].weight, 100)
    }

    func testReplacedExerciseHistoryUsesNewKey() throws {
        let context = try makeContext()
        let workout = try startWorkout(context)
        let item = try XCTUnwrap(workout.orderedExercises.first)
        let replacement = try exercise("incline_db_press", context)
        try WorkoutService.replaceExercise(item, with: replacement, in: context)

        item.orderedSets[0].weight = 40
        item.orderedSets[0].reps = 8
        try WorkoutService.toggleCompleted(item.orderedSets[0], in: context)
        try WorkoutService.finish(workout, in: context)

        XCTAssertEqual(try ExerciseHistory.sessions(forKey: "incline_db_press", in: context).count, 1)
        XCTAssertTrue(try ExerciseHistory.sessions(forKey: "bench_press", in: context).isEmpty)
    }
}
