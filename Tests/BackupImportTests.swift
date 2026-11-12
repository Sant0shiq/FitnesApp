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

    // MARK: - Повторное ревью ChatGPT

    private let bigPhoto = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 5 &+ 3) })

    private func flipByte(nearEndOf file: URL, offsetFromEnd: Int = 10) throws {
        var data = try Data(contentsOf: file)
        data[data.count - offsetFromEnd] ^= 0xFF
        try data.write(to: file)
    }

    /// Папка как ежедневная копия: файлы базы вместе с `-wal`/`-shm` и папкой фото, но без файлов фото.
    /// Ссылка на фото может лежать ещё в `-wal` — проверка должна учитывать и его.
    private func folderWithoutPhotoFiles() throws -> (folder: URL, missing: [String]) {
        let store = try makeStore("photo-\(UUID().uuidString)", weight: 104.2, photo: bigPhoto)
        let folder = root.appendingPathComponent("no-photo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in StoreBackup.storeItems(for: store) where FileManager.default.fileExists(atPath: item.path) {
            try FileManager.default.copyItem(at: item, to: folder.appendingPathComponent(item.lastPathComponent))
        }
        let external = folder.appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA")
        let names = try FileManager.default.contentsOfDirectory(atPath: external.path).sorted()
        XCTAssertEqual(names.count, 1, "крупное фото лежит отдельным файлом")
        for name in names { try FileManager.default.removeItem(at: external.appendingPathComponent(name)) }
        return (folder, names)
    }

    func testArchiveWithoutPhotoFileIsRejectedOnImport() throws {
        let (folder, missing) = try folderWithoutPhotoFiles()
        // Архив корректен сам по себе: размеры и SHA-256 оставшихся файлов верны.
        let archive = root.appendingPathComponent("no-photo.formabackup")
        try BackupArchive.write(folder: folder, to: archive, now: createdAt)
        XCTAssertNoThrow(try BackupArchive.verify(archive))

        XCTAssertThrowsError(try BackupImport.importArchive(archive, backupsDirectory: backups)) {
            XCTAssertEqual($0 as? StoreValidator.Failure, .missingExternalData(missing))
            XCTAssertEqual(BackupsViewModel.importMessage(for: $0),
                           "В копии не хватает фото: она неполная и не загружена. Данные в приложении не изменились.")
        }
        XCTAssertEqual(backupFolderNames(), [], "неполная копия не загружена, временных папок нет")
    }

    func testRestoreFromCopyWithoutPhotoFileIsRefusedBeforeTouchingData() throws {
        let (folder, missing) = try folderWithoutPhotoFiles()
        let current = try makeStore("current-photo", weight: 90)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        let backup = backups.appendingPathComponent("backup-20260101T000000Z", isDirectory: true)
        try FileManager.default.copyItem(at: folder, to: backup)

        XCTAssertThrowsError(try AppDatabase.validateBackup(backup)) {
            XCTAssertEqual($0 as? StoreValidator.Failure, .missingExternalData(missing))
        }
        XCTAssertFalse(AppDatabase.verify(backup), "неполная копия не помечается проверенной")
        try StoreBackup.requestRestore(from: backup, backupsDirectory: backups)
        XCTAssertEqual(AppDatabase.restoreIfRequested(storeURL: current, backupsDirectory: backups, now: createdAt)?.outcome, .failed)
        XCTAssertEqual(try weights(at: current), [90], "текущие данные прежние")
        XCTAssertTrue(try StoreBackup.replacedStores(in: backups).isEmpty, "рабочая база даже не перемещалась")
    }

    func testReimportOfDamagedFileWithSameHeaderFailsAndKeepsGoodCopy() throws {
        let archive = try exportedArchive(photo: bigPhoto)
        let good = try BackupImport.importArchive(archive, backupsDirectory: backups)

        // Тот же заголовок и длина, испорчен байт содержимого.
        let damaged = root.appendingPathComponent("damaged.formabackup")
        try FileManager.default.copyItem(at: archive, to: damaged)
        try flipByte(nearEndOf: damaged)
        XCTAssertEqual(try BackupArchive.readHeader(of: damaged).contentID, try BackupArchive.readHeader(of: archive).contentID)

        XCTAssertThrowsError(try BackupImport.importArchive(damaged, backupsDirectory: backups)) {
            guard case .checksumMismatch? = $0 as? BackupArchive.Failure else {
                return XCTFail("ожидалась ошибка контрольной суммы, получено \($0)")
            }
        }
        let listed = try StoreBackup.importedBackups(in: backups)
        XCTAssertEqual(listed.map(\.url.lastPathComponent), [good.folder.lastPathComponent])
        XCTAssertEqual(listed.first?.isVerified, true, "исправная копия осталась доступной")
        XCTAssertNoThrow(try AppDatabase.validateBackup(good.folder))
    }

    func testInterruptionAfterUnpackPublishesNothingAndRetrySucceeds() throws {
        struct Interrupted: Error {}
        let archive = try exportedArchive(photo: bigPhoto)
        XCTAssertThrowsError(try BackupImport.importArchive(archive, backupsDirectory: backups) { _ in throw Interrupted() })
        XCTAssertTrue(try StoreBackup.importedBackups(in: backups).isEmpty, "до проверки итоговой папки нет")

        // Как после настоящего сбоя: распакованная, но не проверенная временная папка осталась.
        let leftover = backups.appendingPathComponent(BackupImport.stagingPrefix + "crashed", isDirectory: true)
        try BackupArchive.unpack(archive, to: leftover)

        let imported = try BackupImport.importArchive(archive, backupsDirectory: backups)
        XCTAssertTrue(StoreBackup.isVerified(imported.folder))
        XCTAssertFalse(FileManager.default.fileExists(atPath: leftover.path), "остаток прерванной загрузки убран")
        XCTAssertEqual(backupFolderNames(), [imported.folder.lastPathComponent])
    }

    func testUnmarkedFolderFromInterruptedImportIsCompletedOnlyIfIntact() throws {
        let archive = try exportedArchive(photo: bigPhoto)
        let header = try BackupArchive.readHeader(of: archive)
        let folder = StoreBackup.importedFolder(createdAt: header.manifest.createdAt, contentID: header.contentID, in: backups)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)

        // Состояние после прерывания прежней версии: итоговая папка распакована, отметки нет, данные испорчены.
        try BackupArchive.unpack(archive, to: folder)
        let storeFile = folder.appendingPathComponent(StoreBackup.defaultStoreName)
        try flipByte(nearEndOf: storeFile, offsetFromEnd: 200)
        XCTAssertThrowsError(try BackupImport.importArchive(archive, backupsDirectory: backups)) {
            XCTAssertEqual($0 as? BackupImport.Failure, .unfinishedImportDiffers(folder.lastPathComponent))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeFile.path), "чужая папка не удалена")
        XCTAssertFalse(StoreBackup.isVerified(folder), "повреждённые данные не помечены проверенными")

        // Та же папка с неповреждёнными данными доводится до конца.
        try flipByte(nearEndOf: storeFile, offsetFromEnd: 200)
        let imported = try BackupImport.importArchive(archive, backupsDirectory: backups)
        XCTAssertEqual(imported.folder, folder)
        XCTAssertTrue(StoreBackup.isVerified(folder))
    }
}
