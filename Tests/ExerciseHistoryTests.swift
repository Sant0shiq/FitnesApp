import XCTest
import SwiftData
@testable import FitnessApp

/// История упражнения: какие тренировки попадают в список, рекорды и оценка разового максимума.
@MainActor
final class ExerciseHistoryTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func day(_ offset: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 1 + offset, hour: 18))!
    }

    /// Добавляет тренировку с одним упражнением. `sets`: (вес, повторения, выполнен).
    @discardableResult
    private func addWorkout(
        _ context: ModelContext,
        exercise: Exercise,
        date: Date,
        finished: Bool = true,
        title: String = "Тренировка A",
        sets: [(Double, Int, Bool)]
    ) throws -> Workout {
        let workout = Workout(date: date, templateCode: "A", title: title)
        workout.isFinished = finished
        context.insert(workout)

        let item = WorkoutExercise(snapshotOf: exercise, position: 0, targetSets: 3, repMin: 5, repMax: 8)
        context.insert(item)
        item.exercise = exercise
        item.workout = workout

        for (index, value) in sets.enumerated() {
            let set = WorkoutSet(setNumber: index + 1, weight: value.0, reps: value.1)
            set.isCompleted = value.2
            context.insert(set)
            set.workoutExercise = item
        }
        try context.save()
        return workout
    }

    private func makeExercise(_ context: ModelContext, key: String = "bench_press") -> Exercise {
        let exercise = Exercise(key: key, name: "Жим штанги лёжа", muscleGroup: "Грудь")
        context.insert(exercise)
        return exercise
    }

    // MARK: - Оценка разового максимума

    func testEstimatedMaxUsesEpleyFormula() {
        XCTAssertEqual(ExerciseHistory.estimatedOneRepMax(weight: 100, reps: 1), 100, accuracy: 0.001)
        XCTAssertEqual(ExerciseHistory.estimatedOneRepMax(weight: 100, reps: 5), 116.667, accuracy: 0.001)
        XCTAssertEqual(ExerciseHistory.estimatedOneRepMax(weight: 90, reps: 12), 126, accuracy: 0.001)
    }

    func testEstimatedMaxIsZeroWhenItCannotBeEstimated() {
        XCTAssertEqual(ExerciseHistory.estimatedOneRepMax(weight: 100, reps: 0), 0)
        XCTAssertEqual(ExerciseHistory.estimatedOneRepMax(weight: 0, reps: 10), 0)
        XCTAssertEqual(ExerciseHistory.estimatedOneRepMax(weight: 60, reps: 13), 0)
    }

    // MARK: - Список выполнений

    func testSessionsAreNewestFirstAndContainOnlyCompletedSets() throws {
        let context = try makeContext()
        let exercise = makeExercise(context)
        try addWorkout(context, exercise: exercise, date: day(0), sets: [(100, 8, true), (100, 7, true)])
        try addWorkout(context, exercise: exercise, date: day(3), title: "Тренировка B",
                       sets: [(102.5, 6, true), (102.5, 5, false)])

        let sessions = try ExerciseHistory.sessions(forKey: "bench_press", in: context)

        XCTAssertEqual(sessions.map(\.date), [day(3), day(0)])
        XCTAssertEqual(sessions.map(\.id), [0, 1])
        XCTAssertEqual(sessions[0].workoutTitle, "Тренировка B")
        XCTAssertEqual(sessions[0].sets.map(\.reps), [6])
        XCTAssertEqual(sessions[1].sets.map(\.reps), [8, 7])
        XCTAssertEqual(sessions[1].volume, 1500, accuracy: 0.001)
    }

    func testUnfinishedWorkoutsOtherExercisesAndEmptySessionsAreExcluded() throws {
        let context = try makeContext()
        let bench = makeExercise(context)
        let squat = makeExercise(context, key: "squat")
        try addWorkout(context, exercise: bench, date: day(0), sets: [(100, 8, true)])
        try addWorkout(context, exercise: bench, date: day(1), finished: false, sets: [(105, 8, true)])
        try addWorkout(context, exercise: bench, date: day(2), sets: [(110, 8, false)])
        try addWorkout(context, exercise: squat, date: day(3), sets: [(140, 5, true)])

        let sessions = try ExerciseHistory.sessions(forKey: "bench_press", in: context)

        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.topSet?.weight, 100)
    }

    func testHistoryDoesNotChangeStoredData() throws {
        let context = try makeContext()
        let exercise = makeExercise(context)
        try addWorkout(context, exercise: exercise, date: day(0), sets: [(100, 8, true)])

        _ = try ExerciseHistory.sessions(forKey: "bench_press", in: context)

        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSet>()), 1)
    }

    // MARK: - Рекорды

    func testSummaryPicksHeaviestSetAndBestEstimate() throws {
        let context = try makeContext()
        let exercise = makeExercise(context)
        try addWorkout(context, exercise: exercise, date: day(0), sets: [(100, 10, true)])
        try addWorkout(context, exercise: exercise, date: day(3), sets: [(110, 3, true), (100, 6, true)])

        let sessions = try ExerciseHistory.sessions(forKey: "bench_press", in: context)
        let summary = try XCTUnwrap(ExerciseHistory.summary(of: sessions))

        XCTAssertEqual(summary.sessionsCount, 2)
        XCTAssertEqual(summary.bestWeight, 110)
        XCTAssertEqual(summary.bestWeightReps, 3)
        XCTAssertEqual(summary.bestWeightDate, day(3))
        // 100 × 10 → 133,3 больше, чем 110 × 3 → 121.
        XCTAssertEqual(try XCTUnwrap(summary.bestEstimatedMax), 133.333, accuracy: 0.001)
        XCTAssertEqual(summary.bestEstimatedMaxDate, day(0))
    }

    func testSummaryKeepsEarlierDateForEqualResultAndPrefersMoreRepsAtSameWeight() throws {
        let context = try makeContext()
        let exercise = makeExercise(context)
        try addWorkout(context, exercise: exercise, date: day(0), sets: [(100, 6, true)])
        try addWorkout(context, exercise: exercise, date: day(2), sets: [(100, 8, true)])
        try addWorkout(context, exercise: exercise, date: day(4), sets: [(100, 8, true)])

        let sessions = try ExerciseHistory.sessions(forKey: "bench_press", in: context)
        let summary = try XCTUnwrap(ExerciseHistory.summary(of: sessions))

        XCTAssertEqual(summary.bestWeightReps, 8)
        XCTAssertEqual(summary.bestWeightDate, day(2))
    }

    func testSummaryWithoutWeightHasNoEstimate() throws {
        let context = try makeContext()
        let exercise = makeExercise(context, key: "pull_up")
        try addWorkout(context, exercise: exercise, date: day(0), sets: [(0, 12, true), (0, 10, true)])

        let sessions = try ExerciseHistory.sessions(forKey: "pull_up", in: context)
        let summary = try XCTUnwrap(ExerciseHistory.summary(of: sessions))

        XCTAssertEqual(summary.bestWeight, 0)
        XCTAssertEqual(summary.bestWeightReps, 12)
        XCTAssertNil(summary.bestEstimatedMax)
        XCTAssertNil(summary.bestEstimatedMaxDate)
    }

    func testSummaryOfEmptyHistoryIsNil() {
        XCTAssertNil(ExerciseHistory.summary(of: []))
    }
}
