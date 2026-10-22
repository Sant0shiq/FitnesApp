import XCTest
import SwiftData
@testable import FitnessApp

/// Резервные копии с настоящей SwiftData-базой: копия делается так же, как при запуске приложения,
/// затем база восстанавливается из копии и открывается. Проверяются данные, а не байты файлов.
@MainActor
final class StoreRestoreTests: XCTestCase {
    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_790_000_000)
    private let program = WorkoutProgram(code: "T", title: "Тест", focus: "", exercises: [
        ProgramExercise(key: "bench_press", sets: 3, repMin: 5, repMax: 8)
    ])
    private var root: URL!
    private var store: URL!
    private var backups: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("store-restore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = root.appendingPathComponent("default.store")
        backups = root.appendingPathComponent("Backups", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func openContext() throws -> ModelContext {
        ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store)))
    }

    /// Запуск приложения в момент `date`: копия, затем открытие базы. Контейнер сразу закрывается.
    @discardableResult
    private func launch(at date: Date) -> Bool {
        let result = AppDatabase.open(configuration: ModelConfiguration(url: store), backupsDirectory: backups, now: date)
        if case .success = result { return true }
        return false
    }

    /// Данные как в приложении: завершённая тренировка, вес, еда и при желании фото.
    private func fillStore(photo: Data? = nil) throws {
        let context = try openContext()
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

    private func assertOriginalData(_ context: ModelContext, file: StaticString = #filePath, line: UInt = #line) throws {
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        XCTAssertEqual(workouts.count, 1, file: file, line: line)
        let sets = try XCTUnwrap(workouts.first, file: file, line: line).orderedExercises[0].orderedSets
        XCTAssertEqual(sets.map(\.weight), [100, 102.5], file: file, line: line)
        XCTAssertEqual(sets.map(\.reps), [8, 6], file: file, line: line)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).map(\.weight), [108.4], file: file, line: line)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MealEntry>()).map(\.name), ["Плов"], file: file, line: line)
    }

    func testRestoreReturnsDataFromBackupAndKeepsReplacedStore() throws {
        try fillStore()
        XCTAssertTrue(launch(at: start))
        let backup = try XCTUnwrap(StoreBackup.backups(in: backups).last)
        XCTAssertTrue(backup.isVerified, "копия, после которой база открылась, проверенная")

        // После копии данные меняются: вес удалён, добавлена новая запись.
        do {
            let context = try openContext()
            for entry in try context.fetch(FetchDescriptor<WeightEntry>()) {
                context.delete(entry)
            }
            context.insert(WaterEntry(date: start, milliliters: 250))
            try context.save()
        }

        let replaced = try AppDatabase.restore(from: backup.url, storeURL: store, now: start.addingTimeInterval(60))

        try assertOriginalData(try openContext())
        XCTAssertTrue(try openContext().fetch(FetchDescriptor<WaterEntry>()).isEmpty)
        // Прежняя база не удалена: её можно открыть из папки replaced-….
        let previous = ModelContext(try AppDatabase.makeContainer(
            configuration: ModelConfiguration(url: replaced.appendingPathComponent("default.store"))))
        XCTAssertEqual(try previous.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [250])
    }

    func testBackupIncludesProgressPhotosStoredOutsideDatabase() throws {
        let photo = Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try fillStore(photo: photo)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(".default_SUPPORT").path),
                      "большое фото SwiftData хранит рядом с базой")
        XCTAssertTrue(launch(at: start))
        let backup = try XCTUnwrap(StoreBackup.backups(in: backups).last)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.url.appendingPathComponent(".default_SUPPORT").path))

        // Исходная база пропадает целиком, восстанавливаемся только из копии.
        for item in StoreBackup.storeItems(for: store) {
            try? FileManager.default.removeItem(at: item)
        }
        try AppDatabase.restore(from: backup.url, storeURL: store)

        let context = try openContext()
        try assertOriginalData(context)
        let photos = try context.fetch(FetchDescriptor<ProgressPhoto>())
        XCTAssertEqual(photos.count, 1)
        XCTAssertEqual(photos.first?.imageData, photo)
    }

    func testUnopenableStoreKeepsVerifiedBackupsAndCanBeRestored() throws {
        try fillStore()
        for index in 0..<3 {
            XCTAssertTrue(launch(at: start.addingTimeInterval(Double(index) * day)))
        }

        // База перестала открываться.
        for item in StoreBackup.storeItems(for: store).dropFirst() {
            try? FileManager.default.removeItem(at: item)
        }
        try Data(repeating: 0x5A, count: 4096).write(to: store)
        for index in 3..<10 {   // неделя запусков с экраном ошибки
            XCTAssertFalse(launch(at: start.addingTimeInterval(Double(index) * day)))
        }

        let all = try StoreBackup.backups(in: backups)
        XCTAssertEqual(all.filter(\.isVerified).count, StoreBackup.keep, "хорошие копии не вытеснены")
        XCTAssertLessThanOrEqual(all.filter { !$0.isVerified }.count, StoreBackup.keep)

        let latestGood = try XCTUnwrap(all.last(where: \.isVerified))
        try AppDatabase.restore(from: latestGood.url, storeURL: store)
        XCTAssertTrue(launch(at: start.addingTimeInterval(10 * day)))
        try assertOriginalData(try openContext())
    }

    func testRestoreFromBrokenBackupKeepsCurrentStore() throws {
        try fillStore()
        let broken = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data(repeating: 0x5A, count: 4096).write(to: broken.appendingPathComponent("default.store"))

        XCTAssertThrowsError(try AppDatabase.restore(from: broken, storeURL: store))

        try assertOriginalData(try openContext())
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: backups.path).filter { $0.hasPrefix("replaced-") }
        XCTAssertEqual(leftovers, [], "после отката папка прежней базы убрана, база на своём месте")
    }

    func testRestoreRejectsFolderWithoutStoreFile() throws {
        try fillStore()
        let partial = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: true)
        try Data("shm".utf8).write(to: partial.appendingPathComponent("default.store-shm"))

        XCTAssertThrowsError(try AppDatabase.restore(from: partial, storeURL: store))
        try assertOriginalData(try openContext())
    }

    // MARK: - Восстановление с экрана «Резервные копии» (при следующем запуске)

    /// Копия при первом запуске, затем данные меняются: вес удалён, добавлена вода.
    private func backupThenChangeData() throws -> URL {
        try fillStore()
        XCTAssertTrue(launch(at: start))
        let backup = try XCTUnwrap(StoreBackup.backups(in: backups).last)
        let context = try openContext()
        for entry in try context.fetch(FetchDescriptor<WeightEntry>()) {
            context.delete(entry)
        }
        context.insert(WaterEntry(date: start, milliliters: 250))
        try context.save()
        return backup.url
    }

    func testRequestedRestoreRunsOnNextLaunch() throws {
        let backup = try backupThenChangeData()
        try StoreBackup.requestRestore(from: backup, backupsDirectory: backups)
        XCTAssertEqual(StoreBackup.requestedRestore(in: backups)?.lastPathComponent, backup.lastPathComponent)

        XCTAssertTrue(launch(at: start.addingTimeInterval(60)))

        XCTAssertEqual(AppDatabase.lastRestore?.succeeded, true)
        XCTAssertFalse(StoreBackup.hasRestoreRequest(in: backups), "просьба выполнена и убрана")
        try assertOriginalData(try openContext())
        XCTAssertTrue(try openContext().fetch(FetchDescriptor<WaterEntry>()).isEmpty)
        XCTAssertEqual(try StoreBackup.replacedStores(in: backups).count, 1, "прежние данные отложены")
    }

    func testRestoreCanBeUndoneFromDataBeforeRestore() throws {
        let backup = try backupThenChangeData()
        try StoreBackup.requestRestore(from: backup, backupsDirectory: backups)
        XCTAssertTrue(launch(at: start.addingTimeInterval(60)))

        let before = try XCTUnwrap(StoreBackup.replacedStores(in: backups).last)
        try StoreBackup.requestRestore(from: before.url, backupsDirectory: backups)
        XCTAssertTrue(launch(at: start.addingTimeInterval(120)))

        XCTAssertEqual(AppDatabase.lastRestore?.succeeded, true)
        let context = try openContext()
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [250], "вернулось как было")
        XCTAssertTrue(try context.fetch(FetchDescriptor<WeightEntry>()).isEmpty)
    }

    func testFailedRequestedRestoreKeepsDataAndIsNotRepeated() throws {
        try fillStore()
        XCTAssertTrue(launch(at: start))
        let broken = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data(repeating: 0x5A, count: 4096).write(to: broken.appendingPathComponent("default.store"))
        try StoreBackup.requestRestore(from: broken, backupsDirectory: backups)

        XCTAssertTrue(launch(at: start.addingTimeInterval(60)), "текущая база открывается")

        XCTAssertEqual(AppDatabase.lastRestore?.succeeded, false)
        XCTAssertFalse(StoreBackup.hasRestoreRequest(in: backups), "неудачная просьба не повторяется")
        try assertOriginalData(try openContext())
        XCTAssertTrue(launch(at: start.addingTimeInterval(120)))
        XCTAssertNil(AppDatabase.lastRestore)
    }
}

