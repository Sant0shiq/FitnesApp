import XCTest
import SwiftData
@testable import FitnessApp

@MainActor
final class TrainingLimitsTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func workout(_ context: ModelContext, sets: [(Double, Int, Bool)]) throws -> (Workout, WorkoutExercise) {
        let exercise = Exercise(key: "squat", name: "Присед", muscleGroup: "Ноги")
        context.insert(exercise)
        let workout = Workout(date: .now, templateCode: "A", title: "A")
        context.insert(workout)
        let item = WorkoutExercise(snapshotOf: exercise, position: 0, targetSets: sets.count, repMin: 8, repMax: 12)
        context.insert(item)
        item.exercise = exercise
        item.workout = workout
        for (i, v) in sets.enumerated() {
            let set = WorkoutSet(setNumber: i + 1, weight: v.0, reps: v.1)
            set.isCompleted = v.2
            context.insert(set)
            set.workoutExercise = item
        }
        try context.save()
        return (workout, item)
    }

    func testShortenRemovesOnlyTrailingEmptySets() throws {
        let context = try makeContext()
        let (workout, item) = try workout(context, sets: [(100, 8, true), (0, 0, false), (0, 0, false), (0, 0, false)])
        XCTAssertEqual(WorkoutService.setsRemovedByShortening(workout), 2)
        try WorkoutService.shorten(workout, in: context)
        XCTAssertEqual(item.orderedSets.map(\.setNumber), [1, 2])
        XCTAssertEqual(item.orderedSets.first?.weight, 100)
        XCTAssertEqual(item.targetSets, 2)
        XCTAssertEqual(WorkoutService.setsRemovedByShortening(workout), 0)
    }

    func testShortenKeepsFilledSets() throws {
        let context = try makeContext()
        let (workout, item) = try workout(context, sets: [(0, 0, false), (0, 0, false), (80, 10, false), (0, 0, false)])
        try WorkoutService.shorten(workout, in: context)
        // Заполненный третий подход не трогается, поэтому убран только последний пустой.
        XCTAssertEqual(item.orderedSets.count, 3)
        XCTAssertEqual(item.orderedSets.last?.weight, 80)
    }

    func testLimitationsMatchMuscleGroups() {
        let back = TrainingLimitation(areaRaw: "back", title: "Поясница", avoidNote: "без становой")
        let knee = TrainingLimitation(areaRaw: "knee", title: "", isActive: false)
        let other = TrainingLimitation(areaRaw: "unknown", title: "Сердце")
        let all = [back, knee, other]
        XCTAssertEqual(TrainingLimits.matching(all, muscleGroup: "Ноги").map(\.title), ["Поясница"])
        XCTAssertTrue(TrainingLimits.matching(all, muscleGroup: "Руки").isEmpty)
        XCTAssertEqual(TrainingLimits.line(back), "Поясница: без становой")
        XCTAssertEqual(TrainingLimits.line(knee), "Колени")
        XCTAssertEqual(TrainingLimits.area(of: other), .other)
    }
}
