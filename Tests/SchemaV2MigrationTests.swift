import XCTest
import SwiftData
@testable import FitnessApp

/// Миграция SchemaV1 → SchemaV2: данные пользователя сохраняются, новые поля пустые,
/// перед миграцией делается резервная копия, а старые копии остаются пригодными.
@MainActor
final class SchemaV2MigrationTests: XCTestCase {
    private func makeV1Store() throws -> URL {
        let url = try TestStores.makeStoreURL("schema-v2")
        let context = ModelContext(try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self),
            configurations: ModelConfiguration(url: url)
        ))
        let food = SchemaV1.Food(name: "Гречка", kcalPer100g: 343)
        food.proteinPer100g = 12.6
        food.isFavorite = true
        context.insert(food)
        let meal = SchemaV1.Meal(name: "Гречка с курицей")
        let ingredient = SchemaV1.MealIngredient(grams: 150)
        context.insert(meal)
        context.insert(ingredient)
        ingredient.food = food
        ingredient.meal = meal
        ingredient.foodName = "Гречка"
        context.insert(SchemaV1.Exercise(key: "custom_1", name: "Тяга блока", muscleGroup: "Спина"))
        let set = SchemaV1.WorkoutSet(setNumber: 1, weight: 60, reps: 10)
        set.rir = 2
        context.insert(set)
        context.insert(SchemaV1.ProgressPhoto(imageData: Data(repeating: 7, count: 300_000)))
        let settings = SchemaV1.UserSettings()
        settings.calorieGoal = 2300
        context.insert(settings)
        try context.save()
        return url
    }

    func testMigrationKeepsDataAndAddsEmptyFields() throws {
        let url = try makeV1Store()
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: url))

        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        let food = try XCTUnwrap(context.fetch(FetchDescriptor<Food>()).first)
        XCTAssertEqual(food.name, "Гречка")
        XCTAssertEqual(food.proteinPer100g, 12.6)
        XCTAssertTrue(food.isFavorite)
        XCTAssertNil(food.barcode)
        XCTAssertEqual(food.mealIngredients.first?.meal?.name, "Гречка с курицей")

        let exercise = try XCTUnwrap(context.fetch(FetchDescriptor<Exercise>()).first)
        XCTAssertEqual(exercise.key, "custom_1")
        XCTAssertEqual(exercise.equipment, "")
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutSet>()).first?.rir, 2)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ProgressPhoto>()).first?.imageData.count, 300_000)
        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertEqual(settings.calorieGoal, 2300)
        XCTAssertEqual(settings.heightCm, 190)
        XCTAssertEqual([settings.sexRaw, settings.activityLevelRaw, settings.goalRaw], ["", "", ""])
        XCTAssertTrue(try context.fetch(FetchDescriptor<WorkoutPlan>()).isEmpty)

        // Новые поля и модели записываются и читаются после повторного открытия.
        food.barcode = "4600000000001"
        exercise.equipment = "Тренажёр"
        settings.goalRaw = "lose"
        let plan = WorkoutPlan(title: "Спина", focus: "Спина · бицепс")
        context.insert(plan)
        let planExercise = WorkoutPlanExercise(exerciseKey: "custom_1", position: 0, sets: 4, repMin: 8, repMax: 10)
        context.insert(planExercise)
        planExercise.plan = plan
        try context.save()

        XCTAssertFalse(AppDatabase.storeNeedsMigration(at: url))
        let reopened = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<Food>()).first?.barcode, "4600000000001")
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<Exercise>()).first?.equipment, "Тренажёр")
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<UserSettings>()).first?.goalRaw, "lose")
        let savedPlan = try XCTUnwrap(reopened.fetch(FetchDescriptor<WorkoutPlan>()).first)
        XCTAssertEqual(savedPlan.orderedExercises.map(\.exerciseKey), ["custom_1"])
        XCTAssertEqual(savedPlan.orderedExercises.first?.sets, 4)
    }

    func testOpenMakesBackupBeforeMigrationAndBackupStaysValid() throws {
        let url = try makeV1Store()
        let backups = url.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        // Копия уже была сегодня — обычная бы не делалась.
        _ = StoreBackup.backupIfNeeded(storeURL: url, backupsDirectory: backups, now: now.addingTimeInterval(-60))
        let before = try StoreBackup.backups(in: backups, storeName: url.lastPathComponent).count

        let result = AppDatabase.open(configuration: ModelConfiguration(url: url), backupsDirectory: backups, now: now)
        XCTAssertNoThrow(try result.get())

        let all = try StoreBackup.backups(in: backups, storeName: url.lastPathComponent)
        XCTAssertEqual(all.count, before + 1, "внеочередная копия перед миграцией")
        let latest = try XCTUnwrap(all.last).url
        let copiedStore = latest.appendingPathComponent(url.lastPathComponent)
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: copiedStore), "в копии база ещё в версии 1")
        XCTAssertNoThrow(try AppDatabase.validateBackup(latest, storeName: url.lastPathComponent))
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: copiedStore), "проверка копии её не меняет")
    }

    func testNewStoreDoesNotNeedMigration() throws {
        let url = try TestStores.makeStoreURL("schema-v2-new")
        XCTAssertFalse(AppDatabase.storeNeedsMigration(at: url), "файла ещё нет")
        _ = try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url))
        XCTAssertFalse(AppDatabase.storeNeedsMigration(at: url))
    }
}
