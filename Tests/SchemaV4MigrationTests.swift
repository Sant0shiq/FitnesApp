import XCTest
import SwiftData
@testable import FitnessApp

/// Миграция SchemaV3 → SchemaV4: все прежние записи переносятся целиком,
/// появляются пустые «Сон», «Самочувствие» и «Ограничения»; перед миграцией делается копия.
@MainActor
final class SchemaV4MigrationTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_798_000_000)

    private func makeV3Store() throws -> URL {
        let url = try TestStores.makeStoreURL("schema-v4")
        let context = ModelContext(try ModelContainer(
            for: Schema(versionedSchema: SchemaV3.self),
            configurations: ModelConfiguration(url: url)
        ))
        context.insert(WeightEntry(weight: 98.4))
        context.insert(WaterEntry(date: day, milliliters: 500))
        context.insert(MealEntry(date: day, mealType: .lunch, name: "Плов", grams: 300,
                                 nutrition: NutritionValues(kcal: 600, protein: 20, fat: 25, carbs: 70)))
        let exercise = Exercise(key: "bench_press", name: "Жим штанги лёжа", muscleGroup: "Грудь")
        context.insert(exercise)
        let workout = Workout(date: day, templateCode: "A", title: "Тренировка A")
        workout.isFinished = true
        context.insert(workout)
        let item = WorkoutExercise(snapshotOf: exercise, position: 0, targetSets: 3, repMin: 8, repMax: 12)
        context.insert(item)
        item.exercise = exercise
        item.workout = workout
        let set = WorkoutSet(setNumber: 1, weight: 100, reps: 8, rir: 2)
        set.isCompleted = true
        context.insert(set)
        set.workoutExercise = item
        context.insert(PantryItem(name: "Гречка", grams: 400))
        context.insert(ShoppingItem(name: "Курица", grams: 1000, fromMenu: false))
        let settings = UserSettings()
        settings.calorieGoal = 2300
        settings.goalRaw = "lose"
        context.insert(settings)
        try context.save()
        return url
    }

    func testMigrationKeepsEveryRecordAndAddsEmptyTables() throws {
        let url = try makeV3Store()
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: url))

        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).map(\.weight), [98.4])
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).first?.milliliters, 500)
        let meal = try XCTUnwrap(context.fetch(FetchDescriptor<MealEntry>()).first)
        XCTAssertEqual(meal.name, "Плов")
        XCTAssertEqual(meal.kcal, 600)
        let workout = try XCTUnwrap(context.fetch(FetchDescriptor<Workout>()).first)
        XCTAssertTrue(workout.isFinished)
        let savedSet = try XCTUnwrap(workout.workoutExercises.first?.sets.first)
        XCTAssertEqual(savedSet.weight, 100)
        XCTAssertEqual(savedSet.reps, 8)
        XCTAssertEqual(savedSet.rir, 2)
        XCTAssertEqual(workout.workoutExercises.first?.exercise?.key, "bench_press")
        XCTAssertEqual(try context.fetch(FetchDescriptor<PantryItem>()).first?.grams, 400)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ShoppingItem>()).first?.name, "Курица")
        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertEqual(settings.calorieGoal, 2300)
        XCTAssertEqual(settings.goalRaw, "lose")

        XCTAssertTrue(try context.fetch(FetchDescriptor<SleepEntry>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<MoodCheckIn>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<TrainingLimitation>()).isEmpty)

        // Новые таблицы пишутся и читаются после повторного открытия.
        context.insert(SleepEntry(day: day, hours: 7.5, quality: 4, awakenings: 1))
        context.insert(MoodCheckIn(date: day, mood: 4, stress: 2, energy: 3))
        context.insert(TrainingLimitation(areaRaw: "back", title: "Поясница", avoidNote: "Без становой"))
        try context.save()

        XCTAssertFalse(AppDatabase.storeNeedsMigration(at: url))
        let reopened = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<SleepEntry>()).first?.hours, 7.5)
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<MoodCheckIn>()).first?.stress, 2)
        let limitation = try XCTUnwrap(reopened.fetch(FetchDescriptor<TrainingLimitation>()).first)
        XCTAssertEqual(limitation.title, "Поясница")
        XCTAssertTrue(limitation.isActive)
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<WeightEntry>()).count, 1, "старые записи не задвоились")
    }

    func testOpenMakesVerifiedBackupBeforeMigration() throws {
        let url = try makeV3Store()
        let backups = url.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        _ = StoreBackup.backupIfNeeded(storeURL: url, backupsDirectory: backups, now: now.addingTimeInterval(-60))
        let before = try StoreBackup.backups(in: backups, storeName: url.lastPathComponent).count

        XCTAssertNoThrow(try AppDatabase.open(configuration: ModelConfiguration(url: url), backupsDirectory: backups, now: now).get())

        let all = try StoreBackup.backups(in: backups, storeName: url.lastPathComponent)
        XCTAssertEqual(all.count, before + 1, "внеочередная копия перед миграцией")
        let latest = try XCTUnwrap(all.last).url
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: latest.appendingPathComponent(url.lastPathComponent)),
                      "копия осталась в версии 3 — к ней можно вернуться")
        XCTAssertNoThrow(try AppDatabase.validateBackup(latest, storeName: url.lastPathComponent))
    }
}
