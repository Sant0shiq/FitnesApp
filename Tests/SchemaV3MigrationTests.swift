import XCTest
import SwiftData
@testable import FitnessApp

/// Миграция SchemaV2 → SchemaV3: записи сохраняются, появляются пустые «Дома есть» и «Покупки»,
/// перед миграцией делается резервная копия.
@MainActor
final class SchemaV3MigrationTests: XCTestCase {
    private func makeV2Store() throws -> URL {
        let url = try TestStores.makeStoreURL("schema-v3")
        let context = ModelContext(try ModelContainer(
            for: Schema(versionedSchema: SchemaV2.self),
            configurations: ModelConfiguration(url: url)
        ))
        let food = Food(name: "Гречка", kcalPer100g: 343, proteinPer100g: 12.6, fatPer100g: 3.3, carbsPer100g: 62)
        food.barcode = "4600000000001"
        context.insert(food)
        let meal = Meal(name: "Гречка с курицей")
        context.insert(meal)
        let ingredient = MealIngredient(food: food, grams: 150)
        context.insert(ingredient)
        ingredient.meal = meal
        context.insert(WorkoutPlan(title: "Спина", focus: "Спина"))
        context.insert(WeightEntry(weight: 101.5))
        try context.save()
        return url
    }

    func testMigrationKeepsDataAndAddsEmptyLists() throws {
        let url = try makeV2Store()
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: url))

        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Food>()).first?.barcode, "4600000000001")
        let meal = try XCTUnwrap(context.fetch(FetchDescriptor<Meal>()).first)
        XCTAssertEqual(meal.ingredients.first?.foodName, "Гречка")
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkoutPlan>()).first?.title, "Спина")
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).first?.weight, 101.5)
        XCTAssertTrue(try context.fetch(FetchDescriptor<PantryItem>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<ShoppingItem>()).isEmpty)

        try ShoppingPlanner.setPantry(name: "Гречка", grams: 100, in: context)
        try ShoppingPlanner.rebuild(from: [MenuSelection(meal: meal, portions: 2)], in: context)

        XCTAssertFalse(AppDatabase.storeNeedsMigration(at: url))
        let reopened = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<PantryItem>()).first?.grams, 100)
        let item = try XCTUnwrap(reopened.fetch(FetchDescriptor<ShoppingItem>()).first)
        XCTAssertEqual(item.name, "Гречка")
        XCTAssertEqual(item.grams, 200)
    }

    func testOpenMakesBackupBeforeMigration() throws {
        let url = try makeV2Store()
        let backups = url.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        _ = StoreBackup.backupIfNeeded(storeURL: url, backupsDirectory: backups, now: now.addingTimeInterval(-60))
        let before = try StoreBackup.backups(in: backups, storeName: url.lastPathComponent).count

        XCTAssertNoThrow(try AppDatabase.open(configuration: ModelConfiguration(url: url), backupsDirectory: backups, now: now).get())

        let all = try StoreBackup.backups(in: backups, storeName: url.lastPathComponent)
        XCTAssertEqual(all.count, before + 1, "внеочередная копия перед миграцией")
        let latest = try XCTUnwrap(all.last).url
        XCTAssertTrue(AppDatabase.storeNeedsMigration(at: latest.appendingPathComponent(url.lastPathComponent)))
        XCTAssertNoThrow(try AppDatabase.validateBackup(latest, storeName: url.lastPathComponent))
    }
}
