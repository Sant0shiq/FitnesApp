import XCTest
import SwiftData
@testable import FitnessApp

/// Конструктор программы и связь питания с нагрузкой.
@MainActor
final class TrainingPlanBuilderTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    // MARK: - Программа

    func testSplitByDays() {
        XCTAssertEqual(ProgramBuilder.build(days: 2, goal: .gain, experience: .beginner).workouts.count, 2)
        XCTAssertEqual(ProgramBuilder.build(days: 3, goal: .gain, experience: .beginner).workouts.count, 3)
        XCTAssertEqual(ProgramBuilder.build(days: 4, goal: .gain, experience: .beginner).workouts.map(\.title),
                       ["Верх 1", "Низ 1", "Верх 2", "Низ 2"])
        XCTAssertEqual(ProgramBuilder.build(days: 5, goal: .gain, experience: .beginner).workouts.count, 5)
        XCTAssertEqual(ProgramBuilder.build(days: 9, goal: .gain, experience: .beginner).workouts.count, 5)
    }

    func testAllKeysExistInCatalogAndNoDuplicates() {
        let keys = Set(WorkoutPrograms.catalog.map(\.key))
        for days in ProgramBuilder.daysRange {
            for area in LimitationArea.allCases {
                let program = ProgramBuilder.build(days: days, goal: .lose, experience: .intermediate, limitations: [area])
                for workout in program.workouts {
                    XCTAssertFalse(workout.exercises.isEmpty)
                    let wkKeys = workout.exercises.map(\.key)
                    XCTAssertEqual(Set(wkKeys).count, wkKeys.count, "\(days) \(area) \(workout.title)")
                    for key in wkKeys { XCTAssertTrue(keys.contains(key), key) }
                }
            }
        }
    }

    func testGoalAndExperienceChangeTargets() throws {
        let gain = ProgramBuilder.build(days: 4, goal: .gain, experience: .intermediate)
        let bench = try XCTUnwrap(gain.workouts[0].exercises.first { $0.key == "bench_press" })
        XCTAssertEqual(bench.sets, 4)
        XCTAssertEqual(bench.repMin, 6)
        let lose = ProgramBuilder.build(days: 4, goal: .lose, experience: .beginner)
        let bench2 = try XCTUnwrap(lose.workouts[0].exercises.first { $0.key == "bench_press" })
        XCTAssertEqual(bench2.sets, 3)
        XCTAssertEqual(bench2.repMin, 8)
    }

    func testLimitationsSwapExercises() {
        let knee = ProgramBuilder.build(days: 4, goal: .gain, experience: .beginner, limitations: [.knee])
        XCTAssertFalse(knee.workouts.flatMap(\.exercises).contains { $0.key == "leg_extension" })
        let back = ProgramBuilder.build(days: 4, goal: .gain, experience: .beginner, limitations: [.back])
        XCTAssertFalse(back.workouts.flatMap(\.exercises).contains { $0.key == "romanian_deadlift" })
        XCTAssertTrue(back.notes.contains { $0.contains("не медицинская") })
    }

    func testSaveCreatesPlansWithTargets() throws {
        let context = try makeContext()
        let program = ProgramBuilder.build(days: 3, goal: .gain, experience: .beginner)
        let plans = try ProgramBuilder.save(program, in: context)
        XCTAssertEqual(plans.count, 3)
        let stored = try context.fetch(FetchDescriptor<WorkoutPlan>(sortBy: [SortDescriptor(\.position)]))
        XCTAssertEqual(stored.map(\.title), ["Всё тело A", "Всё тело B", "Всё тело C"])
        XCTAssertEqual(stored[0].orderedExercises.map(\.exerciseKey), program.workouts[0].exercises.map(\.key))
        XCTAssertEqual(stored[0].orderedExercises.first?.repMin, 6)
        let exerciseKeys = Set(try context.fetch(FetchDescriptor<Exercise>()).map(\.key))
        XCTAssertTrue(exerciseKeys.isSuperset(of: program.workouts.flatMap(\.exercises).map(\.key)))
    }

    // MARK: - Питание и нагрузка

    func testFuelStates() {
        XCTAssertEqual(TrainingFuel.check(dailyKcal: [3000, 3100, 0], baseline: 2700, fromQuestionnaire: true).state, .surplus)
        XCTAssertEqual(TrainingFuel.check(dailyKcal: [2750, 2650, 2700], baseline: 2700, fromQuestionnaire: true).state, .maintenance)
        XCTAssertEqual(TrainingFuel.check(dailyKcal: [2200, 2300, 2100], baseline: 2700, fromQuestionnaire: true).state, .deficit)
        XCTAssertEqual(TrainingFuel.check(dailyKcal: [3500, 0, 0], baseline: 2700, fromQuestionnaire: true).state, .unknown)
        let check = TrainingFuel.check(dailyKcal: [3000, 3000, 3000], baseline: 2700, fromQuestionnaire: false)
        XCTAssertEqual(check.difference, 300)
        XCTAssertTrue(check.summary?.contains("+300") == true, check.summary ?? "")
    }

    func testDailyKcalSkipsToday() {
        let cal = Calendar.current
        let now = cal.date(bySettingHour: 15, minute: 0, second: 0, of: .now)!
        let yesterday = cal.date(byAdding: .day, value: -1, to: now)!
        let meals = [
            MealEntry(date: now, mealType: .lunch, name: "Сегодня", grams: 100, nutrition: NutritionValues(kcal: 900)),
            MealEntry(date: yesterday, mealType: .lunch, name: "Вчера", grams: 100, nutrition: NutritionValues(kcal: 500)),
            MealEntry(date: yesterday, mealType: .dinner, name: "Вчера 2", grams: 100, nutrition: NutritionValues(kcal: 700)),
        ]
        XCTAssertEqual(TrainingFuel.dailyKcal(meals, before: now, calendar: cal), [1200, 0, 0])
    }

    private func previous(weight: Double, reps: [Int]) -> PreviousResult {
        PreviousResult(date: .now,
                       sets: reps.enumerated().map { SetSnapshot(setNumber: $0.offset + 1, weight: weight, reps: $0.element, rir: nil) },
                       targetSets: 3, repMax: 12)
    }

    func testSurplusAllowsEarlierIncrease() throws {
        let near = previous(weight: 80, reps: [12, 11, 11])
        let normal = try XCTUnwrap(ProgressionAdvisor.tip(for: near, repMin: 8, muscleGroup: "Грудь", unit: "кг"))
        XCTAssertTrue(normal.hasPrefix("Оставь"), normal)
        let surplus = try XCTUnwrap(ProgressionAdvisor.tip(for: near, repMin: 8, muscleGroup: "Грудь", unit: "кг", fuel: .surplus))
        XCTAssertTrue(surplus.contains("82,5") || surplus.contains("82.5"), surplus)
        XCTAssertTrue(ProgressionAdvisor.suggestsIncrease(near, fuel: .surplus))
        XCTAssertFalse(ProgressionAdvisor.suggestsIncrease(near, fuel: .deficit))

        let far = previous(weight: 80, reps: [12, 9, 8])
        let farTip = try XCTUnwrap(ProgressionAdvisor.tip(for: far, repMin: 8, muscleGroup: "Грудь", unit: "кг", fuel: .surplus))
        XCTAssertTrue(farTip.hasPrefix("Оставь"), farTip)
    }

    func testDeficitKeepsIncreaseButWarns() throws {
        let top = previous(weight: 80, reps: [12, 12, 12])
        let text = try XCTUnwrap(ProgressionAdvisor.tip(for: top, repMin: 8, muscleGroup: "Грудь", unit: "кг", fuel: .deficit))
        XCTAssertTrue(text.contains("дефиците"), text)
        XCTAssertTrue(text.contains("80 кг"), text)
    }

    func testLowFuelMeansDeload() throws {
        XCTAssertEqual(TrainingFuel.check(dailyKcal: [1800, 1900, 2000], baseline: 2700, fromQuestionnaire: true).state, .lowFuel)
        XCTAssertEqual(TrainingFuel.check(dailyKcal: [2200, 2200, 0], baseline: 2700, fromQuestionnaire: true).state, .deficit)
        let top = previous(weight: 80, reps: [12, 12, 12])
        let text = try XCTUnwrap(ProgressionAdvisor.tip(for: top, repMin: 8, muscleGroup: "Грудь", unit: "кг", fuel: .lowFuel))
        XCTAssertTrue(text.hasPrefix("Разгрузка"), text)
        XCTAssertTrue(text.contains("72,5") || text.contains("72.5"), text)
        XCTAssertTrue(text.contains("2 подх."), text)
        XCTAssertFalse(ProgressionAdvisor.suggestsIncrease(top, fuel: .lowFuel))
        XCTAssertEqual(ProgressionAdvisor.deloadWeight(top: 100, muscleGroup: "Ноги"), 90)
        XCTAssertEqual(ProgressionAdvisor.deloadWeight(top: 10, muscleGroup: "Плечи"), 9)
    }

    func testCoachSummaryHasLoadAdvice() {
        let low = TrainingFuel.check(dailyKcal: [1800, 1900, 2000], baseline: 2700, fromQuestionnaire: true)
        let input = CoachSummaryInput(goals: Goals(settings: nil), today: .zero, weekKcal: [1900], weekProtein: [120],
                                      workoutsWeek: 2, fuel: low)
        let text = CoachSummary.make(input)
        XCTAssertTrue(text.contains("Нагрузка по питанию"), text)
        XCTAssertTrue(text.contains("разгрузка"), text)
        let surplus = TrainingFuel.check(dailyKcal: [3100, 3000, 3000], baseline: 2700, fromQuestionnaire: false)
        XCTAssertTrue(surplus.coachLine?.contains("можно прибавлять") == true)
        let few = TrainingFuel.check(dailyKcal: [2000, 0, 0], baseline: 2700, fromQuestionnaire: true)
        XCTAssertTrue(few.coachLine?.contains("мало") == true)
        let noBase = TrainingFuel.check(dailyKcal: [2000, 2000, 2000], baseline: 0, fromQuestionnaire: false)
        XCTAssertNil(noBase.coachLine)
    }
}
