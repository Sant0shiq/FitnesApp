import XCTest
import SwiftData
@testable import FitnessApp

/// Версия схемы V1 (Issue #1): база, созданная прежней версией приложения без версии схемы,
/// открывается новой версией без потерь, и файл базы остаётся тем же.
@MainActor
final class AppDatabaseTests: XCTestCase {
    /// Своя папка на каждый тест; удаляется при следующем прогоне, а не сразу (см. TestStores).
    private func makeStoreURL() throws -> URL {
        try TestStores.makeStoreURL("app-database")
    }

    /// Так база открывалась до версии схемы: `.modelContainer(for: AppSchema.models)` — модели тогдашней версии 1.
    private func openLegacy(at url: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(SchemaV1.models), configurations: ModelConfiguration(url: url))
    }

    func testStoreCreatedBeforeVersioningOpensWithCurrentSchema() throws {
        let url = try makeStoreURL()
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        do {
            let context = ModelContext(try openLegacy(at: url))
            let weight = SchemaV1.WeightEntry(date: day, weight: 108.4)
            weight.note = "Утро"
            context.insert(weight)
            let water = SchemaV1.WaterEntry(milliliters: 500)
            water.date = day
            context.insert(water)
            let exercise = SchemaV1.Exercise(key: "bench_press", name: "Жим штанги лёжа", muscleGroup: "Грудь")
            let workout = SchemaV1.Workout(templateCode: "A", title: "Тренировка A")
            let item = SchemaV1.WorkoutExercise(exerciseKey: "bench_press", position: 0)
            let set = SchemaV1.WorkoutSet(setNumber: 1, weight: 100, reps: 8)
            context.insert(exercise)
            context.insert(workout)
            context.insert(item)
            context.insert(set)
            item.exercise = exercise
            item.workout = workout
            set.workoutExercise = item
            try context.save()
        }

        for _ in 0..<2 {   // первое открытие новой версией и повторный запуск
            let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
            let weights = try context.fetch(FetchDescriptor<WeightEntry>())
            XCTAssertEqual(weights.map(\.weight), [108.4])
            XCTAssertEqual(weights.first?.note, "Утро")
            XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [500])
            let workouts = try context.fetch(FetchDescriptor<Workout>())
            XCTAssertEqual(workouts.count, 1)
            let first = workouts.first?.orderedExercises.first?.orderedSets.first
            XCTAssertEqual(first?.weight, 100)
            XCTAssertEqual(first?.reps, 8)
            XCTAssertEqual(workouts.first?.orderedExercises.first?.exercise?.name, "Жим штанги лёжа")
        }
    }

    func testVersionedStoreCanBeWrittenAndReopened() throws {
        let url = try makeStoreURL()
        do {
            let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
            context.insert(WaistEntry(centimeters: 101.5))
            try context.save()
        }
        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaistEntry>()).map(\.centimeters), [101.5])
    }

    func testDefaultStoreIsTheSameFileAsBeforeVersioning() {
        // Файл базы на iPhone не должен смениться: иначе пользователь увидит пустое приложение.
        XCTAssertEqual(AppDatabase.defaultConfiguration(inMemory: false).url, ModelConfiguration().url)
        XCTAssertTrue(AppDatabase.defaultConfiguration(inMemory: true).isStoredInMemoryOnly)
    }

    func testMigrationPlanGoesFromV1ToV4() {
        XCTAssertEqual(AppMigrationPlan.schemas.map { $0.versionIdentifier },
                       [Schema.Version(1, 0, 0), Schema.Version(2, 0, 0), Schema.Version(3, 0, 0), Schema.Version(4, 0, 0)])
        XCTAssertEqual(AppMigrationPlan.stages.count, 3)
        XCTAssertEqual(SchemaV4.models.map { ObjectIdentifier($0) }, AppSchema.models.map { ObjectIdentifier($0) })
        // Каждая версия только добавляет: все прежние сущности остаются с теми же именами.
        let v1 = Set(Schema(versionedSchema: SchemaV1.self).entities.map(\.name))
        let v2 = Set(Schema(versionedSchema: SchemaV2.self).entities.map(\.name))
        let v3 = Set(Schema(versionedSchema: SchemaV3.self).entities.map(\.name))
        let v4 = Set(Schema(versionedSchema: SchemaV4.self).entities.map(\.name))
        XCTAssertTrue(v1.isSubset(of: v2))
        XCTAssertEqual(v2.subtracting(v1), ["WorkoutPlan", "WorkoutPlanExercise"])
        XCTAssertTrue(v2.isSubset(of: v3))
        XCTAssertEqual(v3.subtracting(v2), ["PantryItem", "ShoppingItem"])
        XCTAssertTrue(v3.isSubset(of: v4))
        XCTAssertEqual(v4.subtracting(v3), ["SleepEntry", "MoodCheckIn", "TrainingLimitation"])
    }
}
