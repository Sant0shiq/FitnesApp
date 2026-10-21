import XCTest
import SwiftData
@testable import FitnessApp

/// Надёжность тренировок (Issue #1, PR-B): каждое действие сохраняется сразу, без таймера,
/// введённые данные переживают перезапуск, удалённые подходы не показываются и не ломают нумерацию.
/// «Перезапуск приложения» моделируется новым ModelContainer на том же файле SQLite.
@MainActor
final class WorkoutReliabilityTests: XCTestCase {
    // MARK: - Помощники

    private let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
        ProgramExercise(key: "bench_press", sets: 4, repMin: 5, repMax: 8),
        ProgramExercise(key: "biceps", sets: 2, repMin: 10, repMax: 15)
    ])

    /// Отдельная временная папка на каждый тест; удаляется вместе со служебными файлами SQLite.
    private func makeStoreURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("workout-reliability-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory.appendingPathComponent("store.sqlite")
    }

    private func openContainer(at url: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(url: url))
    }

    /// Новый контейнер и контекст на том же файле — как после перезапуска приложения.
    private func relaunch(_ url: URL) throws -> ModelContext {
        ModelContext(try openContainer(at: url))
    }

    private func onlyWorkout(in context: ModelContext) throws -> Workout {
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.count, 1)
        return try XCTUnwrap(workouts.first)
    }

    private func bench(_ workout: Workout) throws -> WorkoutExercise {
        try XCTUnwrap(workout.orderedExercises.first { $0.exerciseKey == "bench_press" })
    }

    // MARK: - Сохранение введённых данных (уход в фон, перезапуск)

    func testEnteredValuesSurviveRelaunchAfterBackgroundSave() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let first = try XCTUnwrap(try bench(workout).orderedSets.first)
            // Пользователь ввёл значения, но не отметил подход; экран не закрывал.
            first.weight = 82.5
            first.reps = 7
            first.rir = 2
            workout.notes = "Хороший сон"
            // То, что делает экран тренировки при уходе приложения в фон.
            try WorkoutService.save(context, reason: "test background")
        }

        let workout = try onlyWorkout(in: try relaunch(url))
        let first = try XCTUnwrap(try bench(workout).orderedSets.first)
        XCTAssertEqual(first.weight, 82.5)
        XCTAssertEqual(first.reps, 7)
        XCTAssertEqual(first.rir, 2)
        XCTAssertFalse(first.isCompleted)
        XCTAssertEqual(workout.notes, "Хороший сон")
    }

    func testAnyActionAlsoSavesPreviouslyEnteredValues() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let sets = try bench(workout).orderedSets
            sets[1].weight = 60
            sets[1].reps = 10
            // Отметка другого подхода сохраняет и ранее введённые значения.
            try WorkoutService.toggleCompleted(sets[0], in: context)
        }

        let sets = try bench(try onlyWorkout(in: try relaunch(url))).orderedSets
        XCTAssertTrue(sets[0].isCompleted)
        XCTAssertEqual(sets[1].weight, 60)
        XCTAssertEqual(sets[1].reps, 10)
    }

    func testSaveWithoutChangesDoesNothing() throws {
        let context = ModelContext(try openContainer(at: try makeStoreURL()))
        XCTAssertFalse(context.hasChanges)
        XCTAssertNoThrow(try WorkoutService.save(context, reason: "test no changes"))
    }

    // MARK: - Завершение тренировки

    func testFinishIsSavedImmediatelyAndSurvivesRelaunch() throws {
        let url = try makeStoreURL()
        let finishedAt = Date(timeIntervalSince1970: 1_700_003_600)
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(
                program: program, in: context, now: Date(timeIntervalSince1970: 1_700_000_000))
            let sets = try bench(workout).orderedSets
            // Второй и четвёртый подходы остаются пустыми.
            sets[0].weight = 80
            sets[0].reps = 8
            sets[2].weight = 80
            sets[2].reps = 6
            try WorkoutService.finish(workout, in: context, now: finishedAt)

            // Сразу после вызова, без задержки: изменения уже записаны.
            XCTAssertFalse(context.hasChanges)
            XCTAssertTrue(workout.isFinished)
        }

        let workout = try onlyWorkout(in: try relaunch(url))
        XCTAssertTrue(workout.isFinished)
        XCTAssertEqual(workout.finishedAt, finishedAt)
        let sets = try bench(workout).orderedSets
        XCTAssertEqual(sets.map(\.setNumber), [1, 2], "Пустые подходы удалены, номера без пропусков")
        XCTAssertEqual(sets.map(\.reps), [8, 6])
        XCTAssertTrue(sets.allSatisfy(\.isCompleted))
        XCTAssertEqual(workout.completedSetsCount, 2)
    }

    func testFinishedWorkoutIsUsedAsPreviousResultAfterRelaunch() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(
                program: program, in: context, now: Date(timeIntervalSince1970: 1_700_000_000))
            let first = try XCTUnwrap(try bench(workout).orderedSets.first)
            first.weight = 90
            first.reps = 5
            try WorkoutService.finish(workout, in: context, now: Date(timeIntervalSince1970: 1_700_003_600))
        }

        // После перезапуска начинаем новую тренировку: прошлый результат берётся из завершённой.
        let context = try relaunch(url)
        let current = try WorkoutService.startWorkout(
            program: program, in: context, now: Date(timeIntervalSince1970: 1_800_000_000))
        let previous = try XCTUnwrap(WorkoutHistory.previousResult(
            forKey: "bench_press",
            before: current.date,
            excluding: current,
            in: context
        ))
        XCTAssertEqual(previous.sets.map(\.weight), [90])
        XCTAssertEqual(previous.sets.map(\.reps), [5])
    }

    // MARK: - Удаление тренировки

    func testDeleteWorkoutIsSavedImmediatelyWithoutLeftovers() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            try WorkoutService.delete(workout, in: context)
            XCTAssertFalse(context.hasChanges)
        }

        let context = try relaunch(url)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Workout>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<WorkoutExercise>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<WorkoutSet>()).isEmpty)
        XCTAssertFalse(try context.fetch(FetchDescriptor<Exercise>()).isEmpty, "Справочник упражнений не трогается")
    }

    func testDeleteOneWorkoutKeepsOtherWorkouts() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let kept = try WorkoutService.startWorkout(
                program: program, in: context, now: Date(timeIntervalSince1970: 1_700_000_000))
            let keptSet = try XCTUnwrap(try bench(kept).orderedSets.first)
            keptSet.reps = 8
            try WorkoutService.finish(kept, in: context)
            let removed = try WorkoutService.startWorkout(program: program, in: context)
            try WorkoutService.delete(removed, in: context)
        }

        let workout = try onlyWorkout(in: try relaunch(url))
        XCTAssertTrue(workout.isFinished)
        XCTAssertEqual(workout.completedSetsCount, 1)
    }

    func testDeletingAlreadyDeletedWorkoutIsIgnored() throws {
        let context = ModelContext(try openContainer(at: try makeStoreURL()))
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        try WorkoutService.delete(workout, in: context)
        XCTAssertNoThrow(try WorkoutService.delete(workout, in: context))
        XCTAssertTrue(try context.fetch(FetchDescriptor<Workout>()).isEmpty)
    }

    // MARK: - Удаление подходов и нумерация

    func testDeleteSetRenumbersAndSurvivesRelaunch() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let sets = try bench(workout).orderedSets
            for (index, set) in sets.enumerated() { set.reps = index + 1 }
            try WorkoutService.deleteSet(sets[1], in: context)
            XCTAssertEqual(try bench(workout).orderedSets.map(\.setNumber), [1, 2, 3])
        }

        let sets = try bench(try onlyWorkout(in: try relaunch(url))).orderedSets
        XCTAssertEqual(sets.map(\.setNumber), [1, 2, 3])
        XCTAssertEqual(sets.map(\.reps), [1, 3, 4], "Удалён именно второй подход")
    }

    func testOrderedSetsHideDeletedSetBeforeSave() throws {
        let context = ModelContext(try openContainer(at: try makeStoreURL()))
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let item = try bench(workout)
        let sets = item.orderedSets
        sets[0].reps = 5
        sets[0].isCompleted = true
        sets[1].reps = 5
        sets[1].isCompleted = true

        // Удаление ещё не сохранено: на iOS 17 подход может оставаться в связи sets.
        context.delete(sets[1])

        XCTAssertFalse(item.orderedSets.contains { $0.isDeleted })
        XCTAssertEqual(item.orderedSets.count, 3)
        XCTAssertEqual(item.completedSets.count, 1)
        XCTAssertEqual(workout.completedSetsCount, 1)
    }

    func testAddSetAfterUnsavedDeletionDoesNotSkipNumber() throws {
        let context = ModelContext(try openContainer(at: try makeStoreURL()))
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let item = try bench(workout)
        context.delete(try XCTUnwrap(item.orderedSets.last))   // остался подход 1–3

        try WorkoutService.addSet(to: item, in: context)

        XCTAssertEqual(item.orderedSets.map(\.setNumber), [1, 2, 3, 4])
    }

    func testDeletingSameSetTwiceIsIgnored() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let target = try XCTUnwrap(try bench(workout).orderedSets.first)
            try WorkoutService.deleteSet(target, in: context)
            // Повторное подтверждение по уже удалённому подходу.
            XCTAssertNoThrow(try WorkoutService.deleteSet(target, in: context))
        }

        let sets = try bench(try onlyWorkout(in: try relaunch(url))).orderedSets
        XCTAssertEqual(sets.map(\.setNumber), [1, 2, 3])
    }

    // MARK: - Граница транзакции при начале тренировки

    private struct InjectedFailure: Error {}

    private func catalogKeys(in context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<Exercise>()).map(\.key)
    }

    func testStartWorkoutSavesCatalogAndWorkoutTogether() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            try WorkoutService.startWorkout(program: program, in: context)
            XCTAssertFalse(context.hasChanges)
        }

        let context = try relaunch(url)
        let keys = try catalogKeys(in: context)
        XCTAssertEqual(keys.count, Set(keys).count, "справочник без дублей")
        XCTAssertEqual(Set(keys), Set(WorkoutPrograms.catalog.map(\.key)))
        let workout = try onlyWorkout(in: context)
        XCTAssertEqual(workout.orderedExercises.map(\.exerciseKey), ["bench_press", "biceps"])
        XCTAssertEqual(try bench(workout).orderedSets.count, 4)
    }

    func testFailedStartLeavesNoPartialCatalogOrWorkout() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            // Тот же путь, что у startWorkout, но действие падает после вставки справочника и тренировки.
            XCTAssertThrowsError(try WorkoutService.commit(context, action: "test failing start") { () throws -> Void in
                try ExerciseSeeder.insertMissing(in: context)
                context.insert(Workout(date: .now, templateCode: "T", title: "Тест"))
                throw InjectedFailure()
            })
            XCTAssertFalse(context.hasChanges, "rollback убрал всё, что вставило действие")
        }

        do {
            let context = try relaunch(url)
            XCTAssertTrue(try catalogKeys(in: context).isEmpty)
            XCTAssertTrue(try context.fetch(FetchDescriptor<Workout>()).isEmpty)
            // Повторная попытка после ошибки проходит.
            try WorkoutService.startWorkout(program: program, in: context)
        }

        let context = try relaunch(url)
        let keys = try catalogKeys(in: context)
        XCTAssertEqual(keys.count, Set(keys).count, "после повтора справочник без дублей")
        _ = try onlyWorkout(in: context)
    }

    func testFailedActionKeepsEarlierEnteredValues() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let first = try XCTUnwrap(try bench(workout).orderedSets.first)
            first.weight = 70   // введено, но ещё не сохранено

            XCTAssertThrowsError(try WorkoutService.commit(context, action: "test failing action") { () throws -> Void in
                context.insert(Workout(date: .now, templateCode: "T", title: "Лишняя"))
                throw InjectedFailure()
            })
        }

        let workout = try onlyWorkout(in: try relaunch(url))
        XCTAssertEqual(try XCTUnwrap(try bench(workout).orderedSets.first).weight, 70)
    }
}
