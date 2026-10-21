import XCTest
import SwiftData
@testable import FitnessApp

/// Аудит резервных копий (после PR #25): копия делается с настоящей SwiftData-базой,
/// затем база «восстанавливается» из копии в новую папку и открывается приложением.
/// Тесты проверяют целостность данных, а не просто совпадение байтов файлов.
/// Часть тестов описывает ожидаемое поведение, которого сейчас нет: их падение — доказательство проблемы.
@MainActor
final class BackupRestoreAuditTests: XCTestCase {
    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_790_000_000)
    private let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
        ProgramExercise(key: "bench_press", sets: 3, repMin: 5, repMax: 8)
    ])

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("backup-audit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    private func open(_ url: URL) throws -> ModelContext {
        ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: url)))
    }

    /// Заполняет базу так, как это делает приложение: тренировка через WorkoutService, вес, еда.
    private func fillStore(at url: URL, photo: Data? = nil) throws {
        let context = try open(url)
        let workout = try WorkoutService.startWorkout(program: program, in: context, now: start)
        let sets = workout.orderedExercises[0].orderedSets
        sets[0].weight = 100
        sets[0].reps = 8
        sets[1].weight = 102.5
        sets[1].reps = 6
        try WorkoutService.finish(workout, in: context, now: start.addingTimeInterval(3600))
        context.insert(WeightEntry(date: start, weight: 108.4, note: "Утро"))
        context.insert(MealEntry(date: start, mealType: .lunch, name: "Плов", grams: 350,
                                 nutrition: NutritionValues(kcal: 600, protein: 20, fat: 25, carbs: 70)))
        if let photo {
            context.insert(ProgressPhoto(date: start, angle: .front, imageData: photo, isBaseline: true))
        }
        try context.save()
    }

    /// «Восстановление»: файлы копии кладутся в пустую папку под тем же именем базы.
    private func restore(_ backup: URL, into root: URL, storeName: String) throws -> URL {
        let target = root.appendingPathComponent("restored-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for name in try FileManager.default.contentsOfDirectory(atPath: backup.path) {
            try FileManager.default.copyItem(at: backup.appendingPathComponent(name),
                                             to: target.appendingPathComponent(name))
        }
        return target.appendingPathComponent(storeName)
    }

    private func listing(_ directory: URL) -> String {
        let items = FileManager.default.enumerator(atPath: directory.path)?.allObjects as? [String] ?? []
        return items.sorted().joined(separator: ", ")
    }

    func testBackupOfRealStoreRestoresWorkoutsWeightsAndMeals() throws {
        let root = try makeRoot()
        let store = root.appendingPathComponent("default.store")
        try fillStore(at: store)

        let backup = try XCTUnwrap(StoreBackup.backupIfNeeded(
            storeURL: store, backupsDirectory: root.appendingPathComponent("Backups"), now: start))
        print("AUDIT store dir: \(listing(root))")
        print("AUDIT backup dir: \(listing(backup))")

        let context = try open(try restore(backup, into: root, storeName: "default.store"))
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.count, 1)
        let sets = try XCTUnwrap(workouts.first).orderedExercises[0].orderedSets
        XCTAssertEqual(sets.map(\.weight), [100, 102.5])
        XCTAssertEqual(sets.map(\.reps), [8, 6])
        XCTAssertTrue(workouts.first?.isFinished == true)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).map(\.weight), [108.4])
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealEntry>()).map(\.name), ["Плов"])
    }

    /// Фото хранится с `.externalStorage`: большие данные SwiftData кладёт в отдельную папку рядом с базой.
    /// Ожидание: восстановленная копия содержит фото целиком.
    func testRestoredBackupKeepsProgressPhotoData() throws {
        let root = try makeRoot()
        let store = root.appendingPathComponent("default.store")
        let photo = Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try fillStore(at: store, photo: photo)

        let backup = try XCTUnwrap(StoreBackup.backupIfNeeded(
            storeURL: store, backupsDirectory: root.appendingPathComponent("Backups"), now: start))
        print("AUDIT photo store dir: \(listing(root))")
        print("AUDIT photo backup dir: \(listing(backup))")

        let context = try open(try restore(backup, into: root, storeName: "default.store"))
        let photos = try context.fetch(FetchDescriptor<ProgressPhoto>())
        XCTAssertEqual(photos.count, 1)
        XCTAssertEqual(photos.first?.imageData.count, photo.count, "фото потеряно при восстановлении из копии")
    }

    /// База перестала открываться (повреждение или неудачная миграция). Пользователь запускает приложение
    /// несколько дней подряд. Ожидание: хотя бы одна копия всё ещё открывается и содержит данные.
    func testUnopenableStoreDoesNotRotateOutAllGoodBackups() throws {
        let root = try makeRoot()
        let store = root.appendingPathComponent("default.store")
        let backups = root.appendingPathComponent("Backups")
        try fillStore(at: store)
        for index in 0..<3 {
            XCTAssertNotNil(StoreBackup.backupIfNeeded(storeURL: store, backupsDirectory: backups,
                                                        now: start.addingTimeInterval(Double(index) * day)))
        }

        // Повреждаем базу: файл больше не SQLite.
        for suffix in ["-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: store.path + suffix)
        }
        try Data(repeating: 0x5A, count: 4096).write(to: store)
        XCTAssertThrowsError(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store)),
                             "повреждённая база должна не открываться")

        for index in 3..<6 {   // три следующих дня приложение запускается и показывает экран ошибки
            StoreBackup.backupIfNeeded(storeURL: store, backupsDirectory: backups,
                                       now: start.addingTimeInterval(Double(index) * day))
        }

        let remaining = try StoreBackup.backups(in: backups)
        let restorable = remaining.filter { backup in
            guard let url = try? restore(backup.url, into: root, storeName: "default.store"),
                  let context = try? open(url) else { return false }
            return ((try? context.fetch(FetchDescriptor<Workout>()).count) ?? 0) == 1
        }
        print("AUDIT after unopenable launches: \(remaining.count) backups, restorable: \(restorable.count)")
        XCTAssertFalse(restorable.isEmpty, "все хорошие копии вытеснены копиями повреждённой базы")
    }

    /// Приложение убито во время копирования (например, сторожевым таймером при долгом запуске):
    /// осталась папка копии без самой базы. Ожидание: такая папка не считается копией.
    func testInterruptedBackupFolderIsNotTreatedAsBackup() throws {
        let root = try makeRoot()
        let store = root.appendingPathComponent("default.store")
        let backups = root.appendingPathComponent("Backups")
        try fillStore(at: store)
        let partial = backups.appendingPathComponent("backup-20260918T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: true)
        try Data("partial".utf8).write(to: partial.appendingPathComponent("default.store-shm"))
        let partialDate = try XCTUnwrap(StoreBackup.backups(in: backups).first?.date)

        XCTAssertFalse(try StoreBackup.backups(in: backups).contains { $0.url.lastPathComponent == partial.lastPathComponent },
                       "неполная папка считается копией")
        XCTAssertNotNil(StoreBackup.backupIfNeeded(storeURL: store, backupsDirectory: backups,
                                                   now: partialDate.addingTimeInterval(60)),
                        "из-за неполной папки настоящая копия не делается ещё сутки")
    }
}
