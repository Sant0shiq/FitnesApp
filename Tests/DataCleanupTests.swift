import XCTest
import SwiftData
@testable import FitnessApp

@MainActor
final class DataCleanupTests: XCTestCase {
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 12))!

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func day(_ offset: Int) -> Date {
        DayRange.shift(DayRange.start(of: now), byDays: offset).addingTimeInterval(9 * 3600)
    }

    private func count<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }

    /// Справочники, своя еда и программа, настройки + записи за «давно» (−40 дней) и «вчера» (−1).
    private func fill(_ context: ModelContext) throws {
        ExerciseSeeder.seedIfNeeded(in: context)
        FoodSeeder.seedIfNeeded(in: context)
        context.insert(Food(name: "Мой протеин", category: "Другое", kcalPer100g: 380, proteinPer100g: 75,
                            fatPer100g: 6, carbsPer100g: 8, isCustom: true))
        context.insert(Meal(name: "Мой завтрак"))
        context.insert(WorkoutPlan(title: "Моя программа"))
        context.insert(PantryItem(name: "Рис", grams: 1000))
        let settings = UserSettings()
        settings.calorieGoal = 2100
        context.insert(settings)
        context.insert(TrainingLimitation(areaRaw: "knee", title: "Колено"))
        for offset in [-40, -1] {
            let date = day(offset)
            context.insert(MealEntry(date: date, mealType: .lunch, name: "Плов", grams: 300,
                                     nutrition: NutritionValues(kcal: 540, protein: 18, fat: 21, carbs: 69)))
            context.insert(WaterEntry(date: date, milliliters: 250))
            context.insert(WeightEntry(date: date, weight: 100))
            context.insert(DailyActivity(day: DayRange.start(of: date), steps: 9000))
            context.insert(SleepEntry(day: DayRange.start(of: date), hours: 7))
            context.insert(MoodCheckIn(date: date, mood: 4))
            let workout = Workout(date: date, templateCode: "A", title: "A")
            workout.isFinished = true
            workout.finishedAt = date.addingTimeInterval(3600)
            context.insert(workout)
            let set = WorkoutSet(setNumber: 1, weight: 60, reps: 8)
            context.insert(set)
            let exercise = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first)
            let item = WorkoutExercise(snapshotOf: exercise, position: 0, targetSets: 3, repMin: 6, repMax: 10)
            context.insert(item)
            item.workout = workout
            set.workoutExercise = item
        }
        try context.save()
    }

    func testDefaultSelectionClearsJournalButKeepsCatalogsAndSetup() throws {
        let context = try makeContext()
        try fill(context)
        let exercises = try count(Exercise.self, context)
        let builtInFoods = try context.fetchCount(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == false }))

        let removed = try DataCleanup.delete(DataCleanup.Category.defaultSelection, scope: .all, in: context, now: now)

        XCTAssertGreaterThan(removed, 0)
        XCTAssertEqual(try count(MealEntry.self, context), 0)
        XCTAssertEqual(try count(WaterEntry.self, context), 0)
        XCTAssertEqual(try count(WeightEntry.self, context), 0)
        XCTAssertEqual(try count(DailyActivity.self, context), 0)
        XCTAssertEqual(try count(SleepEntry.self, context), 0)
        XCTAssertEqual(try count(MoodCheckIn.self, context), 0)
        XCTAssertEqual(try count(Workout.self, context), 0)
        XCTAssertEqual(try count(WorkoutSet.self, context), 0, "подходы удаляются вместе с тренировкой")
        XCTAssertEqual(try count(WorkoutExercise.self, context), 0)
        // Справочники и свои списки не тронуты.
        XCTAssertEqual(try count(Exercise.self, context), exercises)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == false })), builtInFoods)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == true })), 1)
        XCTAssertEqual(try count(Meal.self, context), 1)
        XCTAssertEqual(try count(WorkoutPlan.self, context), 1)
        XCTAssertEqual(try count(PantryItem.self, context), 1)
        XCTAssertEqual(try count(TrainingLimitation.self, context), 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<UserSettings>()).first?.calorieGoal, 2100)
    }

    func testBeforeDateKeepsRecentRecords() throws {
        let context = try makeContext()
        try fill(context)
        let counts = try DataCleanup.counts([.nutrition, .workouts], scope: .before(day(-7)), in: context, now: now)
        XCTAssertEqual(counts[.nutrition], 2, "еда и вода за −40 дней")
        XCTAssertEqual(counts[.workouts], 1)

        try DataCleanup.delete(DataCleanup.Category.defaultSelection, scope: .before(day(-7)), in: context, now: now)

        XCTAssertEqual(try count(MealEntry.self, context), 1)
        XCTAssertEqual(try count(WeightEntry.self, context), 1)
        XCTAssertEqual(try count(SleepEntry.self, context), 1)
        XCTAssertEqual(try count(Workout.self, context), 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).first?.date, day(-1))
    }

    func testWorkoutInProgressTodayIsKept() throws {
        let context = try makeContext()
        context.insert(Workout(date: now.addingTimeInterval(-1800), templateCode: "B", title: "B"))
        let old = Workout(date: day(-3), templateCode: "C", title: "C")  // брошена давно, не завершена
        context.insert(old)
        try context.save()

        try DataCleanup.delete([.workouts], scope: .all, in: context, now: now)

        let left = try context.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(left.map(\.templateCode), ["B"])
    }

    func testProfileResetLeavesOneDefaultSettings() throws {
        let context = try makeContext()
        try fill(context)

        try DataCleanup.delete([.profile, .myFoods, .myPrograms, .pantry], scope: .all, in: context, now: now)

        let settings = try context.fetch(FetchDescriptor<UserSettings>())
        XCTAssertEqual(settings.count, 1)
        XCTAssertEqual(settings.first?.calorieGoal, UserSettings().calorieGoal)
        XCTAssertEqual(try count(TrainingLimitation.self, context), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == true })), 0)
        XCTAssertGreaterThan(try context.fetchCount(FetchDescriptor<Food>()), 100, "встроенная база продуктов на месте")
        XCTAssertEqual(try count(Meal.self, context), 0)
        XCTAssertEqual(try count(WorkoutPlan.self, context), 0)
        XCTAssertEqual(try count(PantryItem.self, context), 0)
        XCTAssertEqual(try count(MealEntry.self, context), 2, "записи не отмечены — остаются")
    }

    func testNothingSelectedThrows() throws {
        let context = try makeContext()
        XCTAssertThrowsError(try DataCleanup.delete([], scope: .all, in: context, now: now))
    }

    func testRunWithoutBackupRefusesAndKeepsData() throws {
        let context = try makeContext()
        try fill(context)
        XCTAssertThrowsError(try DataCleanup.run([.nutrition], scope: .all, in: context, storeURL: nil, now: now)) { error in
            XCTAssertEqual(error as? DataCleanup.Failure, .backupFailed)
        }
        XCTAssertEqual(try count(MealEntry.self, context), 2)
    }

    func testRunMakesVerifiedBackupBeforeDeleting() throws {
        let folder = try TestStores.makeDirectory("cleanup-live")
        let store = folder.appendingPathComponent(StoreBackup.defaultStoreName)
        let backups = try TestStores.makeDirectory("cleanup-backups")
        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store)))
        context.insert(WeightEntry(date: day(-2), weight: 101.5))
        try context.save()
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "cleanup-\(UUID().uuidString)"))

        let result = try DataCleanup.run([.body], scope: .all, in: context, storeURL: store,
                                         backupsDirectory: backups, defaults: defaults, now: now)

        XCTAssertEqual(result.removed, 1)
        XCTAssertEqual(try count(WeightEntry.self, context), 0)
        let list = try StoreBackup.backups(in: backups)
        XCTAssertEqual(list.count, 1)
        XCTAssertTrue(list[0].isVerified)
        // В копии вес остался.
        let copy = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(
            url: list[0].url.appendingPathComponent(StoreBackup.defaultStoreName))))
        XCTAssertEqual(try copy.fetch(FetchDescriptor<WeightEntry>()).map(\.weight), [101.5])
    }

    func testHunterStartMovesForwardOnly() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "cleanup-\(UUID().uuidString)"))
        let oldStart = DayRange.start(of: day(-60))
        defaults.set(oldStart.timeIntervalSinceReferenceDate, forKey: HunterSettings.startKey)

        DataCleanup.moveHunterStart(scope: .before(day(-10)), defaults: defaults, now: now)
        XCTAssertEqual(HunterSettings.startDate(now: now, defaults), DayRange.start(of: day(-10)))

        DataCleanup.moveHunterStart(scope: .before(day(-30)), defaults: defaults, now: now)
        XCTAssertEqual(HunterSettings.startDate(now: now, defaults), DayRange.start(of: day(-10)), "назад не сдвигается")

        DataCleanup.moveHunterStart(scope: .all, defaults: defaults, now: now)
        XCTAssertEqual(HunterSettings.startDate(now: now, defaults), DayRange.start(of: now))
    }

    func testRecordsWord() {
        XCTAssertEqual(DataCleanupView.recordsWord(1), "запись")
        XCTAssertEqual(DataCleanupView.recordsWord(3), "записи")
        XCTAssertEqual(DataCleanupView.recordsWord(11), "записей")
        XCTAssertEqual(DataCleanupView.recordsWord(22), "записи")
        XCTAssertEqual(DataCleanupView.recordsWord(105), "записей")
    }
}
