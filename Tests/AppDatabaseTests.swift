import XCTest
import SwiftData
@testable import FitnessApp

/// Версия схемы V1 (Issue #1): база, созданная прежней версией приложения без версии схемы,
/// открывается новой версией без потерь, и файл базы остаётся тем же.
@MainActor
final class AppDatabaseTests: XCTestCase {
    private func makeStoreURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("app-database-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory.appendingPathComponent("store.sqlite")
    }

    /// Так база открывалась до версии схемы: `.modelContainer(for: AppSchema.models)`.
    private func openLegacy(at url: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(url: url))
    }

    func testStoreCreatedBeforeVersioningOpensWithSchemaV1() throws {
        let url = try makeStoreURL()
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        do {
            let context = ModelContext(try openLegacy(at: url))
            context.insert(WeightEntry(date: day, weight: 108.4, note: "Утро"))
            context.insert(WaterEntry(date: day, milliliters: 500))
            let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
                ProgramExercise(key: "bench_press", sets: 2, repMin: 5, repMax: 8)
            ])
            ExerciseSeeder.seedIfNeeded(in: context)
            // `try` нужен после PR #16 (startWorkout бросает ошибки); до него — лишь предупреждение.
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            workout.orderedExercises.first?.orderedSets.first?.weight = 100
            workout.orderedExercises.first?.orderedSets.first?.reps = 8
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
            XCTAssertFalse(try context.fetch(FetchDescriptor<Exercise>()).isEmpty)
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

    func testSchemaV1ContainsEveryAppModel() {
        XCTAssertEqual(SchemaV1.models.map { ObjectIdentifier($0) }, AppSchema.models.map { ObjectIdentifier($0) })
        XCTAssertEqual(AppMigrationPlan.schemas.count, 1)
        XCTAssertTrue(AppMigrationPlan.stages.isEmpty, "этапы миграции добавляются только вместе с новой версией схемы")
    }
}
