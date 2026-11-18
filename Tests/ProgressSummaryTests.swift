import XCTest
import SwiftData
@testable import FitnessApp

/// Сводка «Прогресс»: тренировки, объём по неделям, питание за период.
@MainActor
final class ProgressSummaryTests: XCTestCase {
    private var calendar: Calendar { Calendar.current }

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// Полдень дня `offset` относительно 15 марта 2026.
    private func day(_ offset: Int) -> Date {
        let base = calendar.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 12))!
        return calendar.date(byAdding: .day, value: offset, to: base)!
    }

    /// Тренировка с одним упражнением. `sets`: (вес, повторения, выполнен).
    @discardableResult
    private func addWorkout(
        _ context: ModelContext,
        at date: Date,
        finished: Bool = true,
        sets: [(Double, Int, Bool)]
    ) throws -> Workout {
        let exercise = Exercise(key: "bench_\(UUID().uuidString)", name: "Жим", muscleGroup: "Грудь")
        context.insert(exercise)
        let workout = Workout(date: date, templateCode: "A", title: "Тренировка A")
        workout.isFinished = finished
        context.insert(workout)
        let item = WorkoutExercise(snapshotOf: exercise, position: 0, targetSets: 3, repMin: 5, repMax: 8)
        context.insert(item)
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

    private func meal(_ context: ModelContext, at date: Date, kcal: Double, protein: Double) {
        context.insert(MealEntry(
            date: date,
            mealType: .lunch,
            name: "Еда",
            grams: 100,
            nutrition: NutritionValues(kcal: kcal, protein: protein, fat: 0, carbs: 0)
        ))
    }

    // MARK: - Тренировки

    func testWorkoutStatsCountOnlyFinishedWorkoutsInPeriodAndCompletedSets() throws {
        let context = try makeContext()
        try addWorkout(context, at: day(-20), sets: [(100, 5, true)])                 // до периода
        try addWorkout(context, at: day(-5), sets: [(100, 8, true), (100, 6, false)]) // 1 подход, 800 кг
        try addWorkout(context, at: day(-1), sets: [(50, 10, true), (60, 10, true)])  // 2 подхода, 1100 кг
        try addWorkout(context, at: day(0), finished: false, sets: [(200, 5, true)])  // не завершена

        let workouts = try context.fetch(FetchDescriptor<Workout>())
        let stats = ProgressSummary.workoutStats(workouts, since: DayRange.start(of: day(-13)), days: 14)

        XCTAssertEqual(stats.workouts, 2)
        XCTAssertEqual(stats.sets, 3)
        XCTAssertEqual(stats.volume, 1900, accuracy: 0.001)
        XCTAssertEqual(stats.perWeek, 1, accuracy: 0.001)
    }

    func testPerWeekForShortPeriodIsNotInflated() throws {
        let context = try makeContext()
        try addWorkout(context, at: day(-1), sets: [(100, 5, true)])
        try addWorkout(context, at: day(0), sets: [(100, 5, true)])

        let stats = ProgressSummary.workoutStats(
            try context.fetch(FetchDescriptor<Workout>()),
            since: DayRange.start(of: day(-2)),
            days: 3
        )
        // Период короче недели считается как одна неделя.
        XCTAssertEqual(stats.perWeek, 2, accuracy: 0.001)
    }

    func testWeeklyVolumeIncludesEmptyWeeksInOrder() throws {
        let context = try makeContext()
        try addWorkout(context, at: day(-14), sets: [(100, 10, true)])
        try addWorkout(context, at: day(0), sets: [(50, 10, true)])
        try addWorkout(context, at: day(0), sets: [(50, 10, true)])

        let weeks = ProgressSummary.weeklyVolume(
            try context.fetch(FetchDescriptor<Workout>()),
            since: DayRange.start(of: day(-14)),
            now: day(0)
        )

        XCTAssertEqual(weeks.count, 3)
        XCTAssertEqual(weeks.map(\.workouts), [1, 0, 2])
        XCTAssertEqual(weeks.map(\.volume), [1000, 0, 1000])
        XCTAssertEqual(weeks.map(\.weekStart), weeks.map(\.weekStart).sorted())
    }

    func testNoWorkoutsGiveZeroStats() {
        let stats = ProgressSummary.workoutStats([], since: day(-6), days: 7)
        XCTAssertEqual(stats, WorkoutPeriodStats(workouts: 0, sets: 0, volume: 0, perWeek: 0))
    }

    // MARK: - Питание

    func testNutritionAveragesOnlyOverLoggedDays() throws {
        let context = try makeContext()
        meal(context, at: day(-10), kcal: 9000, protein: 900)  // до периода
        meal(context, at: day(-3), kcal: 1500, protein: 100)
        meal(context, at: day(-3), kcal: 1000, protein: 50)
        meal(context, at: day(0), kcal: 2000, protein: 150)
        try context.save()

        let stats = ProgressSummary.nutritionStats(
            try context.fetch(FetchDescriptor<MealEntry>()),
            since: DayRange.start(of: day(-6))
        )

        XCTAssertEqual(stats.daysLogged, 2)
        XCTAssertEqual(stats.averageKcal, 2250, accuracy: 0.001)
        XCTAssertEqual(stats.averageProtein, 150, accuracy: 0.001)
    }

    func testNoMealsGiveZeroDays() {
        XCTAssertEqual(
            ProgressSummary.nutritionStats([], since: day(-6)),
            NutritionPeriodStats(daysLogged: 0, averageKcal: 0, averageProtein: 0)
        )
    }

    // MARK: - Периоды

    func testPeriodStartIsMidnightOfFirstDay() {
        let start = ProgressSummary.start(of: .week, now: day(0))
        XCTAssertEqual(start, DayRange.start(of: day(-6)))
        XCTAssertEqual(ProgressSummary.periods, [.week, .month, .quarter])
    }
}
