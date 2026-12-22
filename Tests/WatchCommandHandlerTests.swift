import XCTest
import SwiftData
@testable import FitnessApp

/// Запросы с Apple Watch: разбор подходов, запись только подтверждённого, вода, формат обмена.
@MainActor
final class WatchCommandHandlerTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func startBench(in context: ModelContext, sets: Int = 2) throws -> Workout {
        let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
            ProgramExercise(key: "bench_press", sets: sets, repMin: 5, repMax: 8)
        ])
        return try WorkoutService.startWorkout(program: program, in: context)
    }

    func testParseWithoutWorkoutAsksToStart() throws {
        let context = try makeContext()
        let reply = WatchCommandHandler.handle(.parseSets(text: "80 на 8"), in: context)
        XCTAssertFalse(reply.ok)
        XCTAssertEqual(reply.message, WatchCommandHandler.noWorkout)
        XCTAssertTrue(reply.drafts.isEmpty)
    }

    func testParseDoesNotWrite() throws {
        let context = try makeContext()
        let workout = try startBench(in: context)
        let reply = WatchCommandHandler.handle(.parseSets(text: "80 на 8"), in: context)
        XCTAssertTrue(reply.ok)
        XCTAssertEqual(reply.drafts.count, 1)
        XCTAssertEqual(reply.drafts.first?.exerciseKey, "bench_press")
        XCTAssertEqual(reply.drafts.first?.weight, 80)
        XCTAssertEqual(reply.drafts.first?.reps, 8)
        XCTAssertEqual(workout.completedSetsCount, 0, "разбор ничего не записывает")
        XCTAssertEqual(reply.snapshot.workoutTitle, workout.title)
    }

    func testLogConfirmedSets() throws {
        let context = try makeContext()
        let workout = try startBench(in: context)
        let name = try XCTUnwrap(workout.orderedExercises.first?.exerciseName)
        let reply = WatchCommandHandler.handle(.logSets([
            WatchSetDraft(exerciseKey: "bench_press", exerciseName: name, weight: 80, reps: 8, count: 2, phrase: "80 на 8"),
            WatchSetDraft(exerciseKey: "unknown", exerciseName: "?", weight: 10, reps: 5, count: 1, phrase: ""),
            WatchSetDraft(exerciseKey: "bench_press", exerciseName: name, weight: 5000, reps: 8, count: 1, phrase: "")
        ]), in: context)
        XCTAssertTrue(reply.ok)
        XCTAssertEqual(reply.message, "Записано подходов: 2")
        XCTAssertEqual(workout.completedSetsCount, 2)
        XCTAssertEqual(reply.snapshot.completedSets, 2)
    }

    func testFinishedWorkoutIsIgnored() throws {
        let context = try makeContext()
        let workout = try startBench(in: context)
        workout.isFinished = true
        try context.save()
        let reply = WatchCommandHandler.handle(.logSets([
            WatchSetDraft(exerciseKey: "bench_press", exerciseName: "", weight: 80, reps: 8, count: 1, phrase: "")
        ]), in: context)
        XCTAssertFalse(reply.ok)
        XCTAssertEqual(workout.completedSetsCount, 0)
    }

    func testOldWorkoutIsNotOpen() throws {
        let context = try makeContext()
        let workout = try startBench(in: context)
        XCTAssertNil(try WatchCommandHandler.openWorkout(in: context, now: workout.date.addingTimeInterval(13 * 3600)))
        XCTAssertNotNil(try WatchCommandHandler.openWorkout(in: context, now: workout.date.addingTimeInterval(3600)))
    }

    func testAddWater() throws {
        let context = try makeContext()
        let reply = WatchCommandHandler.handle(.addWater(milliliters: 250), in: context)
        XCTAssertTrue(reply.ok)
        XCTAssertEqual(reply.snapshot.waterMl, 250)
        XCTAssertFalse(WatchCommandHandler.handle(.addWater(milliliters: 0), in: context).ok)
        XCTAssertFalse(WatchCommandHandler.handle(.addWater(milliliters: 99_999), in: context).ok)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).count, 1)
    }

    func testWireRoundTrip() throws {
        let request = WatchRequest.logSets([WatchSetDraft(exerciseKey: "k", exerciseName: "Жим", weight: nil, reps: 10, count: 3, phrase: "три по десять")])
        XCTAssertEqual(WatchWire.decode(WatchRequest.self, from: WatchWire.encode(request)), request)
        XCTAssertNil(WatchWire.decode(WatchRequest.self, from: ["other": 1]))
        let reply = WatchReply(snapshot: .empty, drafts: [], message: "x", ok: false)
        XCTAssertEqual(WatchWire.decode(WatchReply.self, from: WatchWire.encode(reply)), reply)
    }
}
