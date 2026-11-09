import XCTest
import SwiftData
@testable import FitnessApp

/// Тесты дневника тренировок: создание, подходы, перенумерация, завершение, удаление
/// и сохранность данных после повторного открытия базы (как после перезапуска приложения).
@MainActor
final class WorkoutServiceTests: XCTestCase {
    // MARK: - Помощники

    /// Небольшая программа, чтобы тесты не зависели от изменений программ A/B/C.
    /// Ключ "unknown_exercise" отсутствует в справочнике и должен пропускаться.
    private let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
        ProgramExercise(key: "bench_press", sets: 3, repMin: 5, repMax: 8),
        ProgramExercise(key: "unknown_exercise", sets: 2, repMin: 8, repMax: 12),
        ProgramExercise(key: "biceps", sets: 2, repMin: 10, repMax: 15)
    ])

    private func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    /// Отдельная временная папка на каждый тест: после теста она удаляется целиком
    /// вместе со всеми служебными файлами SQLite (-wal, -shm и др.).
    private func makeStoreURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("workout-service-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory.appendingPathComponent("store.sqlite")
    }

    private func openContainer(at url: URL) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(url: url)
        )
    }

    private func onlyWorkout(in context: ModelContext) throws -> Workout {
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.count, 1)
        return try XCTUnwrap(workouts.first)
    }

    private func numbers(_ item: WorkoutExercise) -> [Int] {
        item.orderedSets.map(\.setNumber)
    }

    // MARK: - Создание тренировки

    func testStartWorkoutCreatesExercisesAndEmptySetsFromProgram() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        let workout = try WorkoutService.startWorkout(program: program, in: context, now: start)

        XCTAssertEqual(workout.templateCode, "T")
        XCTAssertEqual(workout.title, "Тест")
        XCTAssertEqual(workout.date, start)
        XCTAssertFalse(workout.isFinished)
        XCTAssertNil(workout.finishedAt)

        let exercises = workout.orderedExercises
        XCTAssertEqual(exercises.map(\.exerciseKey), ["bench_press", "biceps"], "Неизвестное упражнение пропускается")
        XCTAssertEqual(exercises.map(\.position), [0, 2], "Позиция соответствует месту в программе")

        let bench = exercises[0]
        XCTAssertEqual(bench.exerciseName, "Жим штанги лёжа")
        XCTAssertEqual(bench.targetSets, 3)
        XCTAssertEqual(bench.repMin, 5)
        XCTAssertEqual(bench.repMax, 8)
        XCTAssertNotNil(bench.exercise)
        XCTAssertEqual(numbers(bench), [1, 2, 3])
        XCTAssertTrue(bench.sets.allSatisfy { $0.weight == 0 && $0.reps == 0 && $0.rir == nil && !$0.isCompleted })
        XCTAssertEqual(numbers(exercises[1]), [1, 2])

        XCTAssertFalse(context.hasChanges, "Новая тренировка сохраняется сразу")
    }

    func testStartWorkoutSeedsExerciseCatalogOnlyOnce() throws {
        let context = ModelContext(try makeInMemoryContainer())
        try WorkoutService.startWorkout(program: program, in: context)
        try WorkoutService.startWorkout(program: program, in: context)

        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(exercises.count, WorkoutPrograms.catalog.count)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Workout>()).count, 2)
    }

    func testEveryBuiltInProgramStartsWithAllExercises() throws {
        let context = ModelContext(try makeInMemoryContainer())
        for builtIn in WorkoutPrograms.all {
            let workout = try WorkoutService.startWorkout(program: builtIn, in: context)
            XCTAssertEqual(workout.workoutExercises.count, builtIn.exercises.count, "Программа \(builtIn.code)")
            for (item, planned) in zip(workout.orderedExercises, builtIn.exercises) {
                XCTAssertEqual(item.exerciseKey, planned.key)
                XCTAssertEqual(item.sets.count, max(planned.sets, 1))
            }
        }
    }

    // MARK: - Добавление подходов

    func testAddSetCopiesValuesFromLastSetAndAppendsNumber() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        let last = try XCTUnwrap(bench.orderedSets.last)
        last.weight = 100
        last.reps = 6
        last.rir = 2

        try WorkoutService.addSet(to: bench, in: context)

        XCTAssertEqual(numbers(bench), [1, 2, 3, 4])
        let added = try XCTUnwrap(bench.orderedSets.last)
        XCTAssertEqual(added.weight, 100)
        XCTAssertEqual(added.reps, 6)
        XCTAssertEqual(added.rir, 2)
        XCTAssertFalse(added.isCompleted, "В идущей тренировке новый подход не отмечен")
        XCTAssertFalse(context.hasChanges)
    }

    func testAddSetToExerciseWithoutSetsStartsFromOne() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let biceps = workout.orderedExercises[1]
        for set in biceps.orderedSets {
            try WorkoutService.deleteSet(set, in: context)
        }
        XCTAssertTrue(biceps.orderedSets.isEmpty)

        try WorkoutService.addSet(to: biceps, in: context)

        XCTAssertEqual(numbers(biceps), [1])
        XCTAssertEqual(biceps.orderedSets.first?.weight, 0)
    }

    func testAddSetToFinishedWorkoutIsMarkedCompleted() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        bench.orderedSets[0].weight = 80
        bench.orderedSets[0].reps = 8
        try WorkoutService.finish(workout, in: context)

        try WorkoutService.addSet(to: bench, in: context)

        XCTAssertEqual(numbers(bench), [1, 2])
        XCTAssertTrue(try XCTUnwrap(bench.orderedSets.last).isCompleted, "Правка истории: подход сразу попадает в историю")
    }

    // MARK: - Удаление подходов и перенумерация

    func testDeleteMiddleSetRenumbersRemainingSetsAndKeepsValues() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        for (set, weight) in zip(bench.orderedSets, [60.0, 70.0, 80.0]) {
            set.weight = weight
            set.reps = 8
        }

        try WorkoutService.deleteSet(bench.orderedSets[1], in: context)

        let remaining = bench.orderedSets
        XCTAssertEqual(remaining.map(\.setNumber), [1, 2])
        XCTAssertEqual(remaining.map(\.weight), [60, 80])
        XCTAssertFalse(context.hasChanges, "Удаление сохраняется сразу")

        // Проверяем то, что реально лежит в базе, через новый контекст.
        let reader = ModelContext(context.container)
        let stored = try reader.fetch(FetchDescriptor<WorkoutSet>(sortBy: [SortDescriptor(\WorkoutSet.setNumber)]))
            .filter { $0.workoutExercise?.exerciseKey == "bench_press" }
        XCTAssertEqual(stored.map(\.setNumber), [1, 2])
        XCTAssertEqual(stored.map(\.weight), [60, 80])
    }

    func testDeleteFirstAndLastSetsRenumbers() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        try WorkoutService.addSet(to: bench, in: context)
        for (index, set) in bench.orderedSets.enumerated() {
            set.weight = Double(50 + index * 10)
        }

        try WorkoutService.deleteSet(bench.orderedSets[0], in: context)
        let last = try XCTUnwrap(bench.orderedSets.last)
        try WorkoutService.deleteSet(last, in: context)

        let remaining = bench.orderedSets
        XCTAssertEqual(remaining.map(\.setNumber), [1, 2])
        XCTAssertEqual(remaining.map(\.weight), [60, 70])
    }

    func testDeleteSetDoesNotTouchOtherExercises() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        let biceps = workout.orderedExercises[1]

        try WorkoutService.deleteSet(bench.orderedSets[0], in: context)

        XCTAssertEqual(numbers(biceps), [1, 2])
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSet>()).count, 4)
    }

    func testAddSetAfterDeleteContinuesNumbering() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]

        try WorkoutService.deleteSet(bench.orderedSets[1], in: context)
        try WorkoutService.addSet(to: bench, in: context)

        XCTAssertEqual(bench.orderedSets.map(\.setNumber), [1, 2, 3])
    }

    /// Удаление ПОСЛЕДНЕГО подхода: следующий добавленный подход получает номер без пропуска
    /// и берёт значения из оставшегося последнего подхода, а не из удалённого.
    func testAddSetAfterDeletingLastSetDoesNotSkipNumber() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        for (set, weight) in zip(bench.orderedSets, [60.0, 70.0, 80.0]) {
            set.weight = weight
            set.reps = 8
        }

        try WorkoutService.deleteSet(bench.orderedSets[2], in: context)
        XCTAssertEqual(numbers(bench), [1, 2])

        try WorkoutService.addSet(to: bench, in: context)

        XCTAssertEqual(numbers(bench), [1, 2, 3])
        XCTAssertEqual(bench.orderedSets.map(\.weight), [60, 70, 70], "Копируется вес оставшегося подхода №2, а не удалённого")
    }

    /// Удалены все подходы упражнения: новый подход начинается с №1 и без остаточных значений.
    func testAddSetAfterDeletingAllSetsStartsFromOneWithoutLeftovers() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        for set in bench.orderedSets {
            set.weight = 100
            set.reps = 5
            set.rir = 1
        }
        for set in bench.orderedSets.reversed() {
            try WorkoutService.deleteSet(set, in: context)
        }
        XCTAssertTrue(bench.orderedSets.isEmpty)

        try WorkoutService.addSet(to: bench, in: context)

        XCTAssertEqual(numbers(bench), [1])
        let added = try XCTUnwrap(bench.orderedSets.first)
        XCTAssertEqual(added.weight, 0)
        XCTAssertEqual(added.reps, 0)
        XCTAssertNil(added.rir)
    }

    // MARK: - Отметка «выполнен»

    func testToggleCompletedCarriesWeightToNextEmptySet() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        let first = bench.orderedSets[0]
        first.weight = 90
        first.reps = 7

        try WorkoutService.toggleCompleted(first, in: context)

        XCTAssertTrue(first.isCompleted)
        XCTAssertEqual(bench.orderedSets[1].weight, 90, "Вес переносится в следующий пустой подход")
        XCTAssertEqual(bench.orderedSets[1].reps, 0, "Повторения не переносятся")

        try WorkoutService.toggleCompleted(first, in: context)
        XCTAssertFalse(first.isCompleted)
        XCTAssertFalse(context.hasChanges)
    }

    func testToggleCompletedDoesNotOverwriteFilledNextSet() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        bench.orderedSets[0].weight = 90
        bench.orderedSets[1].weight = 85
        bench.orderedSets[1].reps = 6

        try WorkoutService.toggleCompleted(bench.orderedSets[0], in: context)

        XCTAssertEqual(bench.orderedSets[1].weight, 85)
    }

    // MARK: - Завершение

    func testFinishKeepsSetsWithRepsRemovesEmptySetsAndRenumbers() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        let biceps = workout.orderedExercises[1]
        // Жим: 1 — заполнен, 2 — пустой, 3 — заполнен.
        bench.orderedSets[0].weight = 100
        bench.orderedSets[0].reps = 8
        bench.orderedSets[2].weight = 95
        bench.orderedSets[2].reps = 6
        // Бицепс: 1 — отмечен выполненным вручную, 2 — пустой.
        biceps.orderedSets[0].weight = 15
        biceps.orderedSets[0].reps = 12
        try WorkoutService.toggleCompleted(biceps.orderedSets[0], in: context)
        let finishedAt = Date(timeIntervalSince1970: 1_700_003_600)

        try WorkoutService.finish(workout, in: context, now: finishedAt)

        XCTAssertTrue(workout.isFinished)
        XCTAssertEqual(workout.finishedAt, finishedAt)
        let benchSets = bench.orderedSets
        XCTAssertEqual(benchSets.map(\.setNumber), [1, 2])
        XCTAssertEqual(benchSets.map(\.weight), [100, 95])
        XCTAssertTrue(benchSets.allSatisfy(\.isCompleted))
        XCTAssertEqual(benchSets.map(\.completedAt), [finishedAt, finishedAt])
        let bicepsSets = biceps.orderedSets
        XCTAssertEqual(bicepsSets.map(\.setNumber), [1])
        XCTAssertNotEqual(bicepsSets[0].completedAt, finishedAt, "Время ручной отметки не перезаписывается")
        XCTAssertEqual(workout.completedSetsCount, 3)
        XCTAssertFalse(context.hasChanges)

        let stored = try ModelContext(context.container).fetch(FetchDescriptor<WorkoutSet>())
        XCTAssertEqual(stored.count, 3)
    }

    /// Решение по ревью PR #11: подход с весом без повторений молча не теряется.
    /// Экран завершения находит такие подходы и предупреждает; если пользователь всё же завершает,
    /// они удаляются (вес мог подставиться автоматически после предыдущего подхода).
    func testSetsWithWeightButNoRepsAreReportedBeforeFinish() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let bench = workout.orderedExercises[0]
        bench.orderedSets[0].weight = 100
        bench.orderedSets[0].reps = 8
        bench.orderedSets[1].weight = 100

        let pending = WorkoutService.setsWithWeightButNoReps(in: workout)
        XCTAssertEqual(pending.map(\.setNumber), [2])
        XCTAssertEqual(pending.first?.workoutExercise?.exerciseName, bench.exerciseName)

        try WorkoutService.finish(workout, in: context)

        XCTAssertEqual(bench.orderedSets.count, 1)
        XCTAssertTrue(WorkoutService.setsWithWeightButNoReps(in: workout).isEmpty)
    }

    func testCompletedOrEmptySetsAreNotReportedAsWeightWithoutReps() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let workout = try WorkoutService.startWorkout(program: program, in: context)
        let biceps = workout.orderedExercises[1]
        biceps.orderedSets[0].weight = 15
        biceps.orderedSets[0].reps = 12
        try WorkoutService.toggleCompleted(biceps.orderedSets[0], in: context)
        // Вес перенёсся в следующий подход автоматически — он тоже попадает в предупреждение.
        XCTAssertEqual(WorkoutService.setsWithWeightButNoReps(in: workout).map(\.setNumber), [2])

        biceps.orderedSets[1].weight = 0
        XCTAssertTrue(WorkoutService.setsWithWeightButNoReps(in: workout).isEmpty)
    }

    // MARK: - Удаление тренировки

    func testDeleteWorkoutRemovesOnlyItsExercisesAndSets() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let kept = try WorkoutService.startWorkout(program: program, in: context)
        kept.orderedExercises[0].orderedSets[0].reps = 5
        try WorkoutService.finish(kept, in: context)
        let removed = try WorkoutService.startWorkout(program: program, in: context)

        try WorkoutService.delete(removed, in: context)

        let reader = ModelContext(context.container)
        let workouts = try reader.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.count, 1)
        XCTAssertTrue(workouts[0].isFinished)
        XCTAssertEqual(try reader.fetch(FetchDescriptor<WorkoutExercise>()).count, 2)
        XCTAssertEqual(try reader.fetch(FetchDescriptor<WorkoutSet>()).count, 1)
        XCTAssertEqual(try reader.fetch(FetchDescriptor<Exercise>()).count, WorkoutPrograms.catalog.count,
                       "Справочник упражнений не удаляется вместе с тренировкой")
    }

    // MARK: - Сохранность после перезапуска

    func testFinishedWorkoutSurvivesReopeningPersistentStore() throws {
        let url = try makeStoreURL()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context, now: start)
            workout.notes = "Хорошо"
            let bench = workout.orderedExercises[0]
            bench.orderedSets[0].weight = 100
            bench.orderedSets[0].reps = 8
            bench.orderedSets[0].rir = 2
            try WorkoutService.toggleCompleted(bench.orderedSets[0], in: context)
            bench.orderedSets[1].reps = 7
            bench.orderedSets[2].weight = 100
            bench.orderedSets[2].reps = 7
            try WorkoutService.addSet(to: bench, in: context)
            // Удаляем 3-й подход: 4-й (копия 3-го) становится 3-м.
            try WorkoutService.deleteSet(bench.orderedSets[2], in: context)
            try WorkoutService.finish(workout, in: context, now: end)
        }

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try onlyWorkout(in: context)
            XCTAssertTrue(workout.isFinished)
            XCTAssertEqual(workout.date, start)
            XCTAssertEqual(workout.finishedAt, end)
            XCTAssertEqual(workout.notes, "Хорошо")
            XCTAssertEqual(workout.durationMinutes, 60)

            let exercises = workout.orderedExercises
            XCTAssertEqual(exercises.map(\.exerciseKey), ["bench_press", "biceps"])
            let bench = exercises[0]
            XCTAssertEqual(bench.exerciseName, "Жим штанги лёжа")
            XCTAssertEqual(numbers(bench), [1, 2, 3])
            XCTAssertEqual(bench.orderedSets.map(\.weight), [100, 100, 100])
            XCTAssertEqual(bench.orderedSets.map(\.reps), [8, 7, 7])
            XCTAssertEqual(bench.orderedSets.first?.rir, 2)
            XCTAssertTrue(bench.orderedSets.allSatisfy(\.isCompleted))
            XCTAssertTrue(exercises[1].orderedSets.isEmpty, "Пустые подходы бицепса удалены при завершении")

            // Прошлый результат для следующей тренировки находится после перезапуска.
            let next = try WorkoutService.startWorkout(program: program, in: context, now: end.addingTimeInterval(86_400))
            let previous = try XCTUnwrap(WorkoutHistory.previousResult(
                forKey: "bench_press", before: next.date, excluding: next, in: context
            ))
            XCTAssertEqual(previous.date, start)
            XCTAssertEqual(previous.sets.map(\.reps), [8, 7, 7])
        }
    }

    func testUnfinishedWorkoutWithEnteredValuesSurvivesReopening() throws {
        let url = try makeStoreURL()

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let set = workout.orderedExercises[0].orderedSets[0]
            set.weight = 72.5
            set.reps = 10
            try WorkoutService.toggleCompleted(set, in: context)
        }

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try onlyWorkout(in: context)
            XCTAssertFalse(workout.isFinished, "Незавершённая тренировка остаётся активной")
            let bench = workout.orderedExercises[0]
            XCTAssertEqual(numbers(bench), [1, 2, 3])
            XCTAssertEqual(bench.orderedSets[0].weight, 72.5)
            XCTAssertEqual(bench.orderedSets[0].reps, 10)
            XCTAssertTrue(bench.orderedSets[0].isCompleted)
            XCTAssertEqual(bench.orderedSets[1].weight, 72.5)
        }
    }

    /// Тренировку начали, приложение перезапустилось, тренировку завершили уже после перезапуска.
    func testWorkoutStartedBeforeRestartCanBeFinishedAfterIt() throws {
        let url = try makeStoreURL()
        let end = Date(timeIntervalSince1970: 1_700_003_600)

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let bench = workout.orderedExercises[0]
            bench.orderedSets[0].weight = 100
            bench.orderedSets[0].reps = 8
            bench.orderedSets[1].weight = 100
            bench.orderedSets[1].reps = 6
            try context.save()
        }

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try onlyWorkout(in: context)
            XCTAssertFalse(workout.isFinished)
            try WorkoutService.finish(workout, in: context, now: end)
        }

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try onlyWorkout(in: context)
            XCTAssertTrue(workout.isFinished)
            XCTAssertEqual(workout.finishedAt, end)
            let bench = workout.orderedExercises[0]
            XCTAssertEqual(numbers(bench), [1, 2])
            XCTAssertEqual(bench.orderedSets.map(\.reps), [8, 6])
            XCTAssertTrue(bench.orderedSets.allSatisfy(\.isCompleted))
            XCTAssertTrue(workout.orderedExercises[1].orderedSets.isEmpty)
        }
    }

    /// Прошлый результат берётся из самой поздней ЗАВЕРШЁННОЙ тренировки до текущей,
    /// незавершённые и более поздние тренировки игнорируются.
    func testPreviousResultUsesLatestFinishedWorkoutOnly() throws {
        let context = ModelContext(try makeInMemoryContainer())
        let day: TimeInterval = 86_400
        let base = Date(timeIntervalSince1970: 1_700_000_000)

        func finishedWorkout(at date: Date, reps: Int) throws {
            let workout = try WorkoutService.startWorkout(program: program, in: context, now: date)
            workout.orderedExercises[0].orderedSets[0].weight = 100
            workout.orderedExercises[0].orderedSets[0].reps = reps
            try WorkoutService.finish(workout, in: context, now: date.addingTimeInterval(3600))
        }

        try finishedWorkout(at: base, reps: 5)
        try finishedWorkout(at: base.addingTimeInterval(2 * day), reps: 7)
        // Незавершённая тренировка между ними с заполненным подходом — не должна учитываться.
        let abandoned = try WorkoutService.startWorkout(program: program, in: context, now: base.addingTimeInterval(3 * day))
        abandoned.orderedExercises[0].orderedSets[0].reps = 12
        try WorkoutService.toggleCompleted(abandoned.orderedExercises[0].orderedSets[0], in: context)
        let current = try WorkoutService.startWorkout(program: program, in: context, now: base.addingTimeInterval(4 * day))
        // Завершённая тренировка ПОЗЖЕ текущей — не должна учитываться.
        try finishedWorkout(at: base.addingTimeInterval(5 * day), reps: 9)

        let previous = try XCTUnwrap(WorkoutHistory.previousResult(
            forKey: "bench_press", before: current.date, excluding: current, in: context
        ))
        XCTAssertEqual(previous.date, base.addingTimeInterval(2 * day))
        XCTAssertEqual(previous.sets.map(\.reps), [7])
        XCTAssertNil(WorkoutHistory.previousResult(
            forKey: "biceps", before: current.date, excluding: current, in: context
        ), "У бицепса нет выполненных подходов в прошлых тренировках")
    }

    func testDeletedSetStaysDeletedAfterReopening() throws {
        let url = try makeStoreURL()

        do {
            let context = ModelContext(try openContainer(at: url))
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            let bench = workout.orderedExercises[0]
            for (set, reps) in zip(bench.orderedSets, [8, 7, 6]) {
                set.reps = reps
            }
            try WorkoutService.deleteSet(bench.orderedSets[0], in: context)
        }

        do {
            let context = ModelContext(try openContainer(at: url))
            let bench = try onlyWorkout(in: context).orderedExercises[0]
            XCTAssertEqual(numbers(bench), [1, 2])
            XCTAssertEqual(bench.orderedSets.map(\.reps), [7, 6])
        }
    }
}
