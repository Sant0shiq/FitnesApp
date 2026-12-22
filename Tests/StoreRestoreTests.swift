import XCTest
import SwiftData
import SQLite3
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

    // MARK: - Прерванное восстановление и повторные запуски

    /// Все изменения файлов после `allowedChanges`-го завершаются ошибкой — как будто приложение закрылось.
    private final class CrashingFileManager: FileManager {
        var allowedChanges = 0
        private var changes = 0
        private func change() throws {
            changes += 1
            if changes > allowedChanges { throw CocoaError(.fileWriteUnknown) }
        }
        override func moveItem(at srcURL: URL, to dstURL: URL) throws {
            try change()
            try super.moveItem(at: srcURL, to: dstURL)
        }
        override func copyItem(at srcURL: URL, to dstURL: URL) throws {
            try change()
            try super.copyItem(at: srcURL, to: dstURL)
        }
        override func removeItem(at url: URL) throws {
            try change()
            try super.removeItem(at: url)
        }
    }

    /// Сколько файловых операций делает восстановление: перенос текущих файлов и копирование из копии.
    private func restoreSteps(from backup: URL) -> Int {
        let items = StoreBackup.storeItems(for: store)
        let current = items.filter { FileManager.default.fileExists(atPath: $0.path) }.count
        let copied = items.filter {
            FileManager.default.fileExists(atPath: backup.appendingPathComponent($0.lastPathComponent).path)
        }.count
        return current + copied
    }

    private func assertChangedData(_ message: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let context = try openContext()
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [250], message, file: file, line: line)
        XCTAssertTrue(try context.fetch(FetchDescriptor<WeightEntry>()).isEmpty, message, file: file, line: line)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Workout>()).count, 1, message, file: file, line: line)
    }

    func testRestoreInterruptedAtAnyStepIsRolledBackOnNextLaunch() throws {
        let backup = try backupThenChangeData()
        var step = 0
        while step < restoreSteps(from: backup) {
            let crashing = CrashingFileManager()
            crashing.allowedChanges = step
            XCTAssertThrowsError(try AppDatabase.restore(from: backup, storeURL: store,
                                                         now: start.addingTimeInterval(Double(step + 1)),
                                                         fileManager: crashing), "шаг \(step)")

            XCTAssertTrue(launch(at: start.addingTimeInterval(Double(60 + step))), "шаг \(step): база открывается")
            XCTAssertEqual(AppDatabase.lastRestore?.outcome, .interruptedAndRolledBack, "шаг \(step)")
            try assertChangedData("шаг \(step): прежние данные на месте")
            XCTAssertTrue(try StoreBackup.replacedStores(in: backups).isEmpty, "шаг \(step)")
            step += 1
        }
        XCTAssertGreaterThanOrEqual(step, 2, "проверены прерывания и при переносе, и при копировании")
    }

    func testRestoreInterruptedAfterCheckKeepsRestoredData() throws {
        let backup = try backupThenChangeData()
        let crashing = CrashingFileManager()
        crashing.allowedChanges = restoreSteps(from: backup)   // всё сделано, не удалён только журнал
        try AppDatabase.restore(from: backup, storeURL: store, now: start.addingTimeInterval(1), fileManager: crashing)

        XCTAssertTrue(launch(at: start.addingTimeInterval(60)))
        try assertOriginalData(try openContext())
        XCTAssertTrue(try openContext().fetch(FetchDescriptor<WaterEntry>()).isEmpty, "восстановление не откатилось")
    }

    func testNewRecordsSurviveRelaunchesAfterRestore() throws {
        let backup = try backupThenChangeData()
        try StoreBackup.requestRestore(from: backup, backupsDirectory: backups)
        XCTAssertTrue(launch(at: start.addingTimeInterval(60)))
        XCTAssertEqual(AppDatabase.lastRestore?.outcome, .restored)

        do {
            let context = try openContext()
            context.insert(WaterEntry(date: start, milliliters: 500))
            try context.save()
        }
        for index in 1...3 {   // повторные запуски, в том числе с новой суточной копией
            XCTAssertTrue(launch(at: start.addingTimeInterval(Double(index) * day)))
            XCTAssertNil(AppDatabase.lastRestore, "восстановление не повторяется")
            let context = try openContext()
            XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [500])
            try assertOriginalData(context)
        }
    }

    // MARK: - Проверка копии

    /// Все файлы папки (относительный путь → содержимое).
    private func snapshot(of folder: URL) throws -> [String: Data] {
        var result: [String: Data] = [:]
        let files = try XCTUnwrap(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]))
        for case let file as URL in files {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            result[file.lastPathComponent + "@" + file.deletingLastPathComponent().lastPathComponent] = try Data(contentsOf: file)
        }
        return result
    }

    private func makeFolder(_ name: String) throws -> URL {
        let folder = backups.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func assertRejected(_ folder: URL, _ expected: StoreValidator.Failure? = nil,
                                file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertThrowsError(try AppDatabase.validateBackup(folder), file: file, line: line) { error in
            if let expected {
                XCTAssertEqual(error as? StoreValidator.Failure, expected, file: file, line: line)
            }
        }
        XCTAssertFalse(AppDatabase.verify(folder), "не помечается проверенной", file: file, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(".checked").path),
                       file: file, line: line)
        // Текущая база при попытке восстановиться не меняется.
        XCTAssertThrowsError(try AppDatabase.restore(from: folder, storeURL: store), file: file, line: line)
        try assertOriginalData(try openContext(), file: file, line: line)
    }

    func testRealStoreWithWorkoutsHistoryAndPhotoPassesCheckWithoutChanges() throws {
        try fillStore(photo: Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0 &* 7) }))
        XCTAssertTrue(launch(at: start))
        let backup = try XCTUnwrap(StoreBackup.backups(in: backups).last)
        XCTAssertTrue(backup.isVerified, "копия проверена сама по себе")

        let before = try snapshot(of: backup.url)
        XCTAssertNoThrow(try AppDatabase.validateBackup(backup.url))
        XCTAssertEqual(try snapshot(of: backup.url), before, "проверка не меняет копию")
    }

    func testFolderWithReadmeButWithoutStoreIsRejected() throws {
        try fillStore()
        let folder = try makeFolder("backup-20260101T000000Z")
        try Data("README".utf8).write(to: folder.appendingPathComponent("README.txt"))
        try assertRejected(folder, .missingStore)
    }

    func testEmptyStoreFileIsRejected() throws {
        try fillStore()
        let folder = try makeFolder("backup-20260101T000000Z")
        try Data().write(to: folder.appendingPathComponent("default.store"))
        try assertRejected(folder, .emptyStore)
    }

    func testNonSQLiteFileIsRejected() throws {
        try fillStore()
        let folder = try makeFolder("backup-20260101T000000Z")
        try Data(repeating: 0x5A, count: 8192).write(to: folder.appendingPathComponent("default.store"))
        try assertRejected(folder, .notSQLite)
    }

    func testCorruptedSQLiteStoreIsRejected() throws {
        try fillStore()
        XCTAssertTrue(launch(at: start))
        let good = try XCTUnwrap(StoreBackup.backups(in: backups).last).url
        let folder = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.copyItem(at: good, to: folder)
        // Всё из -wal переносится в основной файл, затем -wal/-shm убираются: портим именно данные базы.
        let storeFile = folder.appendingPathComponent("default.store")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(storeFile.path, &db, SQLITE_OPEN_READWRITE, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        for name in ["default.store-wal", "default.store-shm", ".checked"] {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        // Заголовок SQLite цел, а первая страница (схема) испорчена.
        var bytes = try Data(contentsOf: storeFile)
        XCTAssertGreaterThan(bytes.count, 100)
        for index in 100..<min(bytes.count, 4096) { bytes[index] = 0xA5 }
        try bytes.write(to: storeFile)
        try assertRejected(folder)
    }

    func testStoreOfAnotherSchemaIsRejected() throws {
        try fillStore()
        let folder = try makeFolder("backup-20260101T000000Z")
        do {
            let container = try ModelContainer(for: ForeignRecord.self,
                                               configurations: ModelConfiguration(url: folder.appendingPathComponent("default.store")))
            let context = ModelContext(container)
            context.insert(ForeignRecord(title: "чужая запись"))
            try context.save()
        }
        try assertRejected(folder)
    }
}

/// Модель чужой схемы: база с ней не должна приниматься за копию приложения.
@Model
final class ForeignRecord {
    var title: String
    init(title: String) { self.title = title }
}

