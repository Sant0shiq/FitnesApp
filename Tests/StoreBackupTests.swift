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
            let folder = backup(at: start.addingTimeInterval(Double(index) * day))
            StoreBackup.storeOpened(backup: folder, backupsDirectory: backups)
        }
        for index in 2..<8 {
            _ = backup(at: start.addingTimeInterval(Double(index) * day))
        }
        let all = try StoreBackup.backups(in: backups)
        XCTAssertEqual(all.filter(\.isVerified).map(\.date), [start, start.addingTimeInterval(day)])
        XCTAssertEqual(all.filter { !$0.isVerified }.count, StoreBackup.keep)
    }
}
