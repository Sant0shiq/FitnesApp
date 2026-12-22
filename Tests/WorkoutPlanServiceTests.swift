import XCTest
import SwiftData
@testable import FitnessApp

/// Конструктор своих программ: создание, упражнения, порядок, цели, запуск тренировки,
/// удаление программы без потери истории и сохранность после повторного открытия базы.
@MainActor
final class WorkoutPlanServiceTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        try ExerciseSeeder.insertMissing(in: context)
        try context.save()
        return context
    }

    private func exercise(_ key: String, _ context: ModelContext) throws -> Exercise {
        try XCTUnwrap(WorkoutService.exercise(forKey: key, in: context))
    }

    private func makePlan(_ context: ModelContext, keys: [String] = ["bench_press", "biceps", "abs"]) throws -> WorkoutPlan {
        let plan = try WorkoutPlanService.create(title: "  Верх тела ", focus: "Грудь · руки", in: context)
        for key in keys {
            try WorkoutPlanService.addExercise(try exercise(key, context), to: plan, in: context)
        }
        return plan
    }

    // MARK: - Программа

    func testCreateTrimsTitleAndRejectsEmpty() throws {
        let context = try makeContext()
        let plan = try WorkoutPlanService.create(title: "  Верх тела ", in: context)
        XCTAssertEqual(plan.title, "Верх тела")
        XCTAssertTrue(plan.code.hasPrefix("P-"))
        XCTAssertFalse(context.hasChanges, "Программа сохраняется сразу")

        XCTAssertThrowsError(try WorkoutPlanService.create(title: "   ", in: context)) { error in
            XCTAssertEqual(error as? WorkoutPlanError, .emptyTitle)
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutPlan>()), 1)
    }

    func testNewPlansGoToTheEndOfTheList() throws {
        let context = try makeContext()
        let first = try WorkoutPlanService.create(title: "Первая", in: context)
        let second = try WorkoutPlanService.create(title: "Вторая", in: context)
        XCTAssertLessThan(first.position, second.position)
    }

    func testRenameKeepsCode() throws {
        let context = try makeContext()
        let plan = try makePlan(context)
        let code = plan.code
        try WorkoutPlanService.rename(plan, title: "Пуш", focus: " Грудь ", in: context)
        XCTAssertEqual(plan.title, "Пуш")
        XCTAssertEqual(plan.focus, "Грудь")
        XCTAssertEqual(plan.code, code)
        XCTAssertThrowsError(try WorkoutPlanService.rename(plan, title: "", focus: "", in: context))
        XCTAssertEqual(plan.title, "Пуш")
    }

    // MARK: - Упражнения

    func testAddExercisesKeepsOrderAndRejectsDuplicates() throws {
        let context = try makeContext()
        let plan = try makePlan(context)
        XCTAssertEqual(plan.orderedExercises.map(\.exerciseKey), ["bench_press", "biceps", "abs"])
        XCTAssertEqual(plan.orderedExercises.map(\.position), [0, 1, 2])

        XCTAssertThrowsError(try WorkoutPlanService.addExercise(try exercise("biceps", context), to: plan, in: context)) { error in
            XCTAssertEqual(error as? WorkoutPlanError, .alreadyInPlan("Бицепс"))
        }
        XCTAssertEqual(plan.orderedExercises.count, 3)
    }

    func testMoveAndRemoveRenumberPositions() throws {
        let context = try makeContext()
        let plan = try makePlan(context)

        try WorkoutPlanService.move(in: plan, from: IndexSet(integer: 2), to: 0, in: context)
        XCTAssertEqual(plan.orderedExercises.map(\.exerciseKey), ["abs", "bench_press", "biceps"])
        XCTAssertEqual(plan.orderedExercises.map(\.position), [0, 1, 2])

        try WorkoutPlanService.removeExercise(plan.orderedExercises[1], in: context)
        XCTAssertEqual(plan.orderedExercises.map(\.exerciseKey), ["abs", "biceps"])
        XCTAssertEqual(plan.orderedExercises.map(\.position), [0, 1])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutPlanExercise>()), 2)
    }

    func testTargetIsClampedToSaneValues() throws {
        let context = try makeContext()
        let plan = try makePlan(context, keys: ["bench_press"])
        let item = try XCTUnwrap(plan.orderedExercises.first)

        try WorkoutPlanService.setTarget(item, sets: 4, repMin: 6, repMax: 10, in: context)
        XCTAssertEqual([item.sets, item.repMin, item.repMax], [4, 6, 10])

        try WorkoutPlanService.setTarget(item, sets: 0, repMin: 12, repMax: 5, in: context)
        XCTAssertEqual([item.sets, item.repMin, item.repMax], [1, 12, 12], "«до» не меньше «от»")

        try WorkoutPlanService.setTarget(item, sets: 50, repMin: -3, repMax: 500, in: context)
        XCTAssertEqual([item.sets, item.repMin, item.repMax], [10, 1, 100])
    }

    // MARK: - Тренировка по программе

    func testStartWorkoutFromPlan() throws {
        let context = try makeContext()
        let plan = try makePlan(context, keys: ["bench_press", "biceps"])
        try WorkoutPlanService.setTarget(plan.orderedExercises[0], sets: 5, repMin: 3, repMax: 5, in: context)

        let workout = try WorkoutService.startWorkout(program: WorkoutPlanService.program(for: plan), in: context)

        XCTAssertEqual(workout.templateCode, plan.code)
        XCTAssertEqual(workout.title, "Верх тела")
        XCTAssertEqual(workout.orderedExercises.map(\.exerciseKey), ["bench_press", "biceps"])
        let bench = workout.orderedExercises[0]
        XCTAssertEqual([bench.targetSets, bench.repMin, bench.repMax], [5, 3, 5])
        XCTAssertEqual(bench.sets.count, 5)
    }

    func testDeletingPlanKeepsWorkoutHistory() throws {
        let context = try makeContext()
        let plan = try makePlan(context)
        let code = plan.code
        let workout = try WorkoutService.startWorkout(program: WorkoutPlanService.program(for: plan), in: context)
        let setsBefore = workout.orderedExercises.flatMap(\.sets).count

        try WorkoutPlanService.delete(plan, in: context)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutPlan>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutPlanExercise>()), 0, "Упражнения программы удаляются вместе с ней")
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.count, 1)
        XCTAssertEqual(workouts.first?.templateCode, code)
        XCTAssertEqual(workouts.first?.orderedExercises.flatMap(\.sets).count, setsBefore)
        XCTAssertGreaterThan(try context.fetchCount(FetchDescriptor<Exercise>()), 0, "Справочник упражнений не тронут")
    }

    func testPlanSurvivesReopen() throws {
        let url = try TestStores.makeStoreURL("workout-plan")
        let code: String
        do {
            let container = try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(url: url))
            let context = ModelContext(container)
            try ExerciseSeeder.insertMissing(in: context)
            let plan = try makePlan(context)
            try WorkoutPlanService.move(in: plan, from: IndexSet(integer: 0), to: 3, in: context)
            code = plan.code
        }
        let container = try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(url: url))
        let plans = try ModelContext(container).fetch(FetchDescriptor<WorkoutPlan>())
        XCTAssertEqual(plans.count, 1)
        XCTAssertEqual(plans.first?.code, code)
        XCTAssertEqual(plans.first?.orderedExercises.map(\.exerciseKey), ["biceps", "abs", "bench_press"])
    }

    // MARK: - Круг A → B → C и значки

    func testCustomWorkoutsDoNotShiftSuggestedProgram() {
        let custom = Workout(date: .now, templateCode: "P-123", title: "Верх тела")
        let lastBuiltIn = Workout(date: .now.addingTimeInterval(-86_400), templateCode: "A", title: "Тренировка A")
        let model = WorkoutsOverviewViewModel(finished: [custom, lastBuiltIn], active: [])
        XCTAssertEqual(model.suggestedCode, "B")
        XCTAssertEqual(WorkoutsOverviewViewModel(finished: [custom], active: []).suggestedCode, "A")
    }

    func testHistoryBadge() {
        XCTAssertEqual(WorkoutPrograms.badge(code: "B", title: "Тренировка B"), "B")
        XCTAssertEqual(WorkoutPrograms.badge(code: "P-3F2A", title: "верх тела"), "В")
        XCTAssertEqual(WorkoutPrograms.badge(code: "P-3F2A", title: ""), "•")
        XCTAssertFalse(WorkoutPrograms.isBuiltIn(code: "P-3F2A"))
    }
}
