import XCTest
@testable import FitnessApp

/// Резервные копии файла базы (Issue #1): копия делается до открытия базы,
/// не чаще раза в сутки, хранятся 3 последние, сама база не трогается.
final class StoreBackupTests: XCTestCase {
    private var root: URL!
    private var store: URL!
    private var backups: URL!
    private let day: TimeInterval = 24 * 60 * 60
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("store-backup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = root.appendingPathComponent("default.store")
        backups = root.appendingPathComponent("Backups")
        try Data("db".utf8).write(to: store)
        try Data("wal".utf8).write(to: URL(fileURLWithPath: store.path + "-wal"))
        try Data("shm".utf8).write(to: URL(fileURLWithPath: store.path + "-shm"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func backup(at date: Date) -> URL? {
        StoreBackup.backupIfNeeded(storeURL: store, backupsDirectory: backups, now: date)
    }

    func testCopiesStoreWithWalAndShmAndKeepsOriginal() throws {
        let folder = try XCTUnwrap(backup(at: start))
        for (name, text) in [("default.store", "db"), ("default.store-wal", "wal"), ("default.store-shm", "shm")] {
            XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8), text)
        }
        XCTAssertEqual(try String(contentsOf: store, encoding: .utf8), "db", "сама база не меняется")
    }

    /// Перед миграцией схемы копия делается, даже если сегодня копия уже была.
    func testForcedBackupIgnoresDailyLimit() throws {
        XCTAssertNotNil(backup(at: start))
        XCTAssertNil(backup(at: start.addingTimeInterval(60)), "обычная копия — не чаще раза в сутки")
        let forced = StoreBackup.backupIfNeeded(
            storeURL: store, backupsDirectory: backups, now: start.addingTimeInterval(120), force: true)
        XCTAssertNotNil(forced)
        XCTAssertEqual(try String(contentsOf: XCTUnwrap(forced).appendingPathComponent("default.store"), encoding: .utf8), "db")
    }

    func testNoBackupBeforeFirstLaunch() throws {
        try FileManager.default.removeItem(at: store)
        XCTAssertNil(backup(at: start))
        XCTAssertFalse(FileManager.default.fileExists(atPath: backups.path))
    }

    func testAtMostOneBackupPerDay() throws {
        XCTAssertNotNil(backup(at: start))
        XCTAssertNil(backup(at: start.addingTimeInterval(day - 60)))
        XCTAssertNotNil(backup(at: start.addingTimeInterval(day)))
        XCTAssertEqual(try StoreBackup.backups(in: backups).count, 2)
    }

    func testKeepsOnlyThreeNewestBackups() throws {
        for index in 0..<5 {
            XCTAssertNotNil(backup(at: start.addingTimeInterval(Double(index) * day)))
        }
        let dates = try StoreBackup.backups(in: backups).map(\.date)
        XCTAssertEqual(dates, (2..<5).map { start.addingTimeInterval(Double($0) * day) })
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.path))
    }

    func testClockMovedBackStillBacksUp() throws {
        XCTAssertNotNil(backup(at: start))
        XCTAssertNotNil(backup(at: start.addingTimeInterval(-2 * day)))
    }

    func testUnrelatedFilesInBackupFolderAreIgnoredAndKept() throws {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        let note = backups.appendingPathComponent("README.txt")
        try Data("keep".utf8).write(to: note)
        for index in 0..<4 {
            _ = backup(at: start.addingTimeInterval(Double(index) * day))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: note.path))
        XCTAssertEqual(try StoreBackup.backups(in: backups).count, 3)
    }

    func testCopiesExternalDataFolderOfStore() throws {
        let support = root.appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: support.appendingPathComponent("A1"))
        let folder = try XCTUnwrap(backup(at: start))
        let copied = folder.appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA/A1")
        XCTAssertEqual(try String(contentsOf: copied, encoding: .utf8), "photo")
    }

    func testInterruptedCopyIsNotCountedAndIsCleanedUp() throws {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        // Прерванное копирование прежней версии: папка без файла базы.
        let partial = backups.appendingPathComponent("backup-20260918T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: true)
        try Data("shm".utf8).write(to: partial.appendingPathComponent("default.store-shm"))
        // Прерванное копирование новой версии: временная папка.
        let temporary = backups.appendingPathComponent("tmp-20260918T000000Z-1", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)

        XCTAssertTrue(try StoreBackup.backups(in: backups).isEmpty)
        XCTAssertNotNil(backup(at: start))
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.path))
        XCTAssertEqual(try StoreBackup.backups(in: backups).count, 1)
    }

    func testVerifiedBackupsAreNotPushedOutByUnverified() throws {
        for index in 0..<2 {
            let folder = try XCTUnwrap(backup(at: start.addingTimeInterval(Double(index) * day)))
            XCTAssertTrue(StoreBackup.markVerified(folder))
            StoreBackup.pruneOldBackups(in: backups)
        }
        for index in 2..<8 {
            _ = backup(at: start.addingTimeInterval(Double(index) * day))
        }
        let all = try StoreBackup.backups(in: backups)
        XCTAssertEqual(all.filter(\.isVerified).map(\.date), [start, start.addingTimeInterval(day)])
        XCTAssertEqual(all.filter { !$0.isVerified }.count, StoreBackup.keep)
    }

    // MARK: - Откат восстановления

    /// Переносы файлов начиная с `failFrom`-го (считая с 1) завершаются ошибкой.
    private final class FailingMoves: FileManager {
        var failFrom = Int.max
        private(set) var moves = 0
        override func moveItem(at srcURL: URL, to dstURL: URL) throws {
            moves += 1
            if moves >= failFrom { throw CocoaError(.fileWriteUnknown) }
            try super.moveItem(at: srcURL, to: dstURL)
        }
    }

    private struct ValidationFailed: Error {}

    /// База с фото и копия с другим содержимым.
    private func prepareRestore() throws -> URL {
        let support = root.appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: support.appendingPathComponent("A1"))
        let folder = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("old-db".utf8).write(to: folder.appendingPathComponent("default.store"))
        return folder
    }

    private func assertOriginalStore(file: StaticString = #filePath, line: UInt = #line) throws {
        for (name, text) in [("default.store", "db"), ("default.store-wal", "wal"), ("default.store-shm", "shm"),
                             (".default_SUPPORT/_EXTERNAL_DATA/A1", "photo")] {
            XCTAssertEqual(try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8), text,
                           name, file: file, line: line)
        }
    }

    private func replacedFolders() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("replaced-") }
    }

    func testFailureWhileMovingCurrentStoreKeepsFilesNotYetMoved() throws {
        let folder = try prepareRestore()
        let fileManager = FailingMoves()
        fileManager.failFrom = 2   // база перенесена, -wal — уже нет
        XCTAssertThrowsError(try StoreBackup.restore(from: folder, to: store, fileManager: fileManager) { _ in })
        // Возврат базы — тоже перенос, он падает: база остаётся в replaced-…, остальное на месте.
        let replaced = try XCTUnwrap(try replacedFolders().first)
        XCTAssertEqual(try String(contentsOf: replaced.appendingPathComponent("default.store"), encoding: .utf8), "db")
        for (name, text) in [("default.store-wal", "wal"), ("default.store-shm", "shm"),
                             (".default_SUPPORT/_EXTERNAL_DATA/A1", "photo")] {
            XCTAssertEqual(try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8), text, name)
        }
    }

    func testFailedValidationReturnsWholeStore() throws {
        let folder = try prepareRestore()
        XCTAssertThrowsError(try StoreBackup.restore(from: folder, to: store) { _ in throw ValidationFailed() })
        try assertOriginalStore()
        XCTAssertEqual(try replacedFolders(), [], "всё вернулось — временная папка убрана")
    }

    func testStoreThatCannotBeReturnedStaysInReplacedFolder() throws {
        let folder = try prepareRestore()
        let fileManager = FailingMoves()
        fileManager.failFrom = 5   // 4 файла перенесены, все возвраты падают
        XCTAssertThrowsError(try StoreBackup.restore(from: folder, to: store, fileManager: fileManager) { _ in
            throw ValidationFailed()
        })
        let replaced = try XCTUnwrap(try replacedFolders().first, "прежняя база не удалена")
        for (name, text) in [("default.store", "db"), ("default.store-wal", "wal"), ("default.store-shm", "shm"),
                             (".default_SUPPORT/_EXTERNAL_DATA/A1", "photo")] {
            XCTAssertEqual(try String(contentsOf: replaced.appendingPathComponent(name), encoding: .utf8), text, name)
        }
    }

    // MARK: - Просьба о восстановлении

    func testRestoreRequestAcceptsOnlyBackupFolderNames() throws {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        XCTAssertThrowsError(try StoreBackup.requestRestore(from: root.appendingPathComponent(".."), backupsDirectory: backups))
        XCTAssertThrowsError(try StoreBackup.requestRestore(from: root, backupsDirectory: backups))
        XCTAssertFalse(StoreBackup.hasRestoreRequest(in: backups))

        let folder = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try StoreBackup.requestRestore(from: folder, backupsDirectory: backups)
        XCTAssertEqual(StoreBackup.requestedRestore(in: backups)?.lastPathComponent, folder.lastPathComponent)
        try StoreBackup.removeRestoreRequest(backupsDirectory: backups)
        XCTAssertNil(StoreBackup.requestedRestore(in: backups))
    }

    func testUnreadableRestoreRequestIsRemovedWithoutTouchingStore() throws {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        try Data("../../etc".utf8).write(to: backups.appendingPathComponent("restore-request"))
        XCTAssertNil(StoreBackup.requestedRestore(in: backups))
        XCTAssertNil(AppDatabase.restoreIfRequested(storeURL: store, backupsDirectory: backups, now: start))
        XCTAssertFalse(StoreBackup.hasRestoreRequest(in: backups))
        XCTAssertEqual(try String(contentsOf: store, encoding: .utf8), "db")
    }

    func testReplacedStoresAreListedSeparatelyFromBackups() throws {
        let folder = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("old-db".utf8).write(to: folder.appendingPathComponent("default.store"))
        let replaced = try StoreBackup.restore(from: folder, to: store, now: start) { _ in }

        XCTAssertEqual(try StoreBackup.backups(in: backups).map(\.url.lastPathComponent), [folder.lastPathComponent])
        let listed = try StoreBackup.replacedStores(in: backups)
        XCTAssertEqual(listed.map(\.url.lastPathComponent), [replaced.lastPathComponent])
        XCTAssertEqual(listed.first?.date, start)
        XCTAssertGreaterThan(StoreBackup.size(of: replaced), 0)
    }

    // MARK: - Состав копии

    func testBackupListRequiresExactNonEmptyStoreFile() throws {
        for (folderName, fileName, contents) in [
            ("backup-20260101T000000Z", "README.txt", Data("readme".utf8)),
            ("backup-20260102T000000Z", "other.sqlite", Data("db".utf8)),
            ("backup-20260103T000000Z", "default.store", Data())
        ] {
            let folder = backups.appendingPathComponent(folderName, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try contents.write(to: folder.appendingPathComponent(fileName))
            XCTAssertThrowsError(try StoreBackup.restore(from: folder, to: store) { _ in }, folderName)
        }
        XCTAssertTrue(try StoreBackup.backups(in: backups).isEmpty)
        XCTAssertEqual(try String(contentsOf: store, encoding: .utf8), "db", "база не тронута")
    }

    func testOldVerifiedMarkerIsNotTrusted() throws {
        let folder = try XCTUnwrap(backup(at: start))
        try Data().write(to: folder.appendingPathComponent(".verified"))   // отметка прежней версии
        XCTAssertEqual(try StoreBackup.backups(in: backups).map(\.isVerified), [false])
        XCTAssertTrue(StoreBackup.markVerified(folder))
        XCTAssertEqual(try StoreBackup.backups(in: backups).map(\.isVerified), [true])
    }

    // MARK: - Безопасность просьбы о восстановлении

    /// Удаление файлов с именем `failingName` завершается ошибкой.
    private final class FailingRemoval: FileManager {
        var failingName = ""
        override func removeItem(at url: URL) throws {
            if url.lastPathComponent == failingName { throw CocoaError(.fileWriteNoPermission) }
            try super.removeItem(at: url)
        }
    }

    func testRestoreRequestThatCannotBeRemovedIsNotExecuted() throws {
        let folder = try prepareRestore()
        try StoreBackup.requestRestore(from: folder, backupsDirectory: backups)
        let fileManager = FailingRemoval()
        fileManager.failingName = "restore-request"

        let result = AppDatabase.restoreIfRequested(storeURL: store, backupsDirectory: backups, now: start,
                                                    fileManager: fileManager)

        XCTAssertEqual(result?.outcome, .requestNotRemoved)
        try assertOriginalStore()
        XCTAssertEqual(try replacedFolders(), [], "к базе не прикасались")
        XCTAssertTrue(StoreBackup.hasRestoreRequest(in: backups))
        XCTAssertThrowsError(try StoreBackup.removeRestoreRequest(backupsDirectory: backups, fileManager: fileManager))
    }

    func testCommittedRestoreWhoseJournalWasNotRemovedIsNotRolledBack() throws {
        let folder = try prepareRestore()
        let fileManager = FailingRemoval()
        fileManager.failingName = "restore-journal"   // как будто приложение закрылось сразу после проверки
        try StoreBackup.restore(from: folder, to: store, fileManager: fileManager) { _ in }

        XCTAssertEqual(try StoreBackup.recoverInterruptedRestore(storeURL: store, backupsDirectory: backups), .completed)
        XCTAssertEqual(try String(contentsOf: store, encoding: .utf8), "old-db", "восстановленная база осталась")
        XCTAssertNil(try StoreBackup.recoverInterruptedRestore(storeURL: store, backupsDirectory: backups))
    }

    func testNewRestoreIsRefusedWhileJournalExists() throws {
        let folder = try prepareRestore()
        let fileManager = FailingMoves()
        fileManager.failFrom = 2   // откат тоже не удался — журнал остаётся
        XCTAssertThrowsError(try StoreBackup.restore(from: folder, to: store, fileManager: fileManager) { _ in })
        XCTAssertThrowsError(try StoreBackup.restore(from: folder, to: store) { _ in }) { error in
            guard case StoreBackup.RestoreError.restoreInProgress = error else {
                return XCTFail("ожидалась restoreInProgress, получено \(error)")
            }
        }
        // При следующем запуске прежняя база возвращается целиком.
        XCTAssertEqual(try StoreBackup.recoverInterruptedRestore(storeURL: store, backupsDirectory: backups), .rolledBack)
        try assertOriginalStore()
        XCTAssertEqual(try replacedFolders(), [])
    }
}

