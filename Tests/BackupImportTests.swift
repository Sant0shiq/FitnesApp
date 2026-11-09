import XCTest
import SwiftData
@testable import FitnessApp

/// Загрузка копии из «Файлов» (P0): файл проверяется целиком, рабочая база не меняется,
/// восстановление идёт обычным путём (просьба → запуск → журнал и откат), прежние данные сохраняются.
@MainActor
final class BackupImportTests: XCTestCase {
    /// Папки с базами не удаляются после теста (SwiftData может держать файлы, см. PR #34).
    private lazy var root: URL = {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("backup-import-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private let createdAt = Date(timeIntervalSince1970: 1_790_000_000)

    private var backups: URL { root.appendingPathComponent("Backups", isDirectory: true) }

    private func makeStore(_ name: String, weight: Double, photo: Data? = nil) throws -> URL {
        let folder = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = folder.appendingPathComponent(StoreBackup.defaultStoreName)
        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store)))
        context.insert(WeightEntry(date: createdAt, weight: weight))
        if let photo { context.insert(ProgressPhoto(angle: .front, imageData: photo)) }
        try context.save()
        return store
    }

    private func exportedArchive(weight: Double = 104.2, photo: Data? = nil) throws -> URL {
        let store = try makeStore("source-\(UUID().uuidString)", weight: weight, photo: photo)
        return try BackupExport.export(storeURL: store, to: root.appendingPathComponent("Export-\(UUID().uuidString)"), now: createdAt)
    }

    private func weights(at store: URL) throws -> [Double] {
        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store)))
        return try context.fetch(FetchDescriptor<WeightEntry>()).map(\.weight)
    }

    private func backupFolderNames() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: backups.path)) ?? []).sorted()
    }

    func testImportedBackupIsVerifiedListedAndRestorable() throws {
        let photo = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })
        let archive = try exportedArchive(photo: photo)
        let current = try makeStore("current", weight: 90)

        let imported = try BackupImport.importArchive(archive, backupsDirectory: backups)
        XCTAssertEqual(imported.createdAt, createdAt)
        XCTAssertTrue(imported.folder.lastPathComponent.hasPrefix(StoreBackup.importedPrefix))
        XCTAssertEqual(try weights(at: current), [90], "загрузка сама рабочую базу не меняет")

        let listed = try StoreBackup.importedBackups(in: backups)
        XCTAssertEqual(listed.map(\.date), [createdAt], "в списке дата создания копии")
        XCTAssertEqual(listed.first?.isVerified, true)
        XCTAssertTrue(try StoreBackup.backups(in: backups).isEmpty, "не смешивается с ежедневными копиями")

        // Подтверждение → просьба → восстановление при запуске.
        try StoreBackup.requestRestore(from: imported.folder, backupsDirectory: backups)
        XCTAssertEqual(StoreBackup.requestedRestore(in: backups)?.lastPathComponent, imported.folder.lastPathComponent)
        let result = AppDatabase.restoreIfRequested(storeURL: current, backupsDirectory: backups, now: createdAt.addingTimeInterval(60))
        XCTAssertEqual(result?.outcome, .restored)
        XCTAssertEqual(try weights(at: current), [104.2])
        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: current)))
        XCTAssertEqual(try context.fetch(FetchDescriptor<ProgressPhoto>()).first?.imageData, photo, "фото восстановлено")

        // Прежние данные не удалены: лежат в «Данные до восстановления».
        let replaced = try XCTUnwrap(try StoreBackup.replacedStores(in: backups).last)
        XCTAssertEqual(try weights(at: replaced.url.appendingPathComponent(StoreBackup.defaultStoreName)), [90])
    }

    func testSameFileImportedTwiceKeepsOneCopy() throws {
        let archive = try exportedArchive()
        let first = try BackupImport.importArchive(archive, backupsDirectory: backups)
        let second = try BackupImport.importArchive(archive, backupsDirectory: backups)
        XCTAssertEqual(first, second)
        XCTAssertEqual(try StoreBackup.importedBackups(in: backups).count, 1)
    }

    func testTamperedFileIsRejectedWithoutTrace() throws {
        let archive = try exportedArchive()
        var data = try Data(contentsOf: archive)
        data[data.count - 10] ^= 0xFF
        try data.write(to: archive)

        XCTAssertThrowsError(try BackupImport.importArchive(archive, backupsDirectory: backups)) {
            guard case .checksumMismatch? = $0 as? BackupArchive.Failure else {
                return XCTFail("ожидалась ошибка контрольной суммы, получено \($0)")
            }
        }
        XCTAssertEqual(backupFolderNames(), [], "ни копии, ни временных папок")
    }

    func testWellFormedArchiveWithBrokenDatabaseIsRemoved() throws {
        // Файл верного формата с верными суммами, но внутри не база приложения.
        let folder = root.appendingPathComponent("fake", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(repeating: 0x42, count: 8192).write(to: folder.appendingPathComponent(StoreBackup.defaultStoreName))
        let archive = root.appendingPathComponent("fake.formabackup")
        try BackupArchive.write(folder: folder, to: archive, now: createdAt)

        XCTAssertThrowsError(try BackupImport.importArchive(archive, backupsDirectory: backups)) {
            XCTAssertEqual($0 as? StoreValidator.Failure, .notSQLite)
        }
        XCTAssertEqual(backupFolderNames(), [], "непрошедшая проверку копия удалена")
    }

    func testNonBackupFileGetsClearMessage() throws {
        let file = root.appendingPathComponent("photo.jpg")
        try Data("\u{FF}\u{D8}\u{FF} not a backup at all".utf8).write(to: file)
        XCTAssertThrowsError(try BackupImport.importArchive(file, backupsDirectory: backups)) {
            XCTAssertEqual(BackupsViewModel.importMessage(for: $0), "Это не файл резервной копии приложения.")
        }
    }

    func testRequestRestoreAcceptsImportedButNotArbitraryNames() throws {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        XCTAssertNoThrow(try StoreBackup.requestRestore(
            from: backups.appendingPathComponent("imported-20260101T000000Z"), backupsDirectory: backups))
        XCTAssertThrowsError(try StoreBackup.requestRestore(
            from: backups.appendingPathComponent("other-20260101T000000Z"), backupsDirectory: backups))
    }

    func testDifferentBackupsWithSameCreationTimeStayDistinct() throws {
        // Ревью ChatGPT: две разные копии с одной датой не должны подменять друг друга.
        let photoA = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        let photoB = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 11) })
        let archiveA = try exportedArchive(weight: 101, photo: photoA)
        let archiveB = try exportedArchive(weight: 99, photo: photoB)
        XCTAssertEqual(try BackupArchive.readManifest(of: archiveA).createdAt, try BackupArchive.readManifest(of: archiveB).createdAt)

        let importedA = try BackupImport.importArchive(archiveA, backupsDirectory: backups)
        let importedB = try BackupImport.importArchive(archiveB, backupsDirectory: backups)
        XCTAssertNotEqual(importedA.folder, importedB.folder, "разное содержимое — разные папки")
        XCTAssertEqual(try StoreBackup.importedBackups(in: backups).count, 2)
        XCTAssertEqual(try weights(at: importedA.folder.appendingPathComponent(StoreBackup.defaultStoreName)), [101])

        // Восстанавливается именно выбранная копия B — с её весом и фото.
        let current = try makeStore("current-b", weight: 80)
        try StoreBackup.requestRestore(from: importedB.folder, backupsDirectory: backups)
        XCTAssertEqual(AppDatabase.restoreIfRequested(storeURL: current, backupsDirectory: backups, now: createdAt)?.outcome, .restored)
        XCTAssertEqual(try weights(at: current), [99])
        let context = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: current)))
        XCTAssertEqual(try context.fetch(FetchDescriptor<ProgressPhoto>()).first?.imageData, photoB)
    }
}
