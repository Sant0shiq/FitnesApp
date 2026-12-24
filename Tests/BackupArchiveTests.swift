import CryptoKit
import XCTest
import SwiftData
@testable import FitnessApp

/// Файл копии `.formabackup` (P0, экспорт в «Файлы»): полный круг «база с фото → файл → распаковка»,
/// и отказ на каждом виде испорченного или опасного файла.
@MainActor
final class BackupArchiveTests: XCTestCase {
    /// Папки с базами не удаляются после теста: SwiftData может ещё держать файлы открытыми
    /// (см. сбой тестового окружения в PR #34). Временная папка симулятора чистится системой.
    private lazy var root: URL = {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("backup-archive-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    // MARK: - Помощники

    /// Настоящая база приложения с весом и фото (фото крупное, чтобы SwiftData вынесла его во внешнюю папку).
    private func makeStore(photoBytes: Int = 400_000) throws -> (store: URL, photo: Data) {
        let folder = root.appendingPathComponent("live-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = folder.appendingPathComponent(StoreBackup.defaultStoreName)
        let photo = Data((0..<photoBytes).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
        let container = try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store))
        let context = ModelContext(container)
        context.insert(WeightEntry(date: Date(timeIntervalSince1970: 1_790_000_000), weight: 104.2, note: "Утро"))
        context.insert(ProgressPhoto(angle: .front, imageData: photo))
        try context.save()
        return (store, photo)
    }

    /// Простая папка копии без SQLite: для проверок формата, где база не открывается.
    private func makePlainFolder() throws -> URL {
        let folder = root.appendingPathComponent("plain-\(UUID().uuidString)", isDirectory: true)
        let support = folder.appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try Data("database".utf8).write(to: folder.appendingPathComponent("default.store"))
        try Data("wal".utf8).write(to: folder.appendingPathComponent("default.store-wal"))
        try Data("photo".utf8).write(to: support.appendingPathComponent("ABC"))
        try Data("marker".utf8).write(to: folder.appendingPathComponent(".checked"))
        return folder
    }

    private func archiveURL() -> URL {
        root.appendingPathComponent("\(UUID().uuidString).formabackup")
    }

    private func encode(_ manifest: BackupArchive.Manifest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(manifest)
    }

    /// Собирает файл вручную — так можно подложить любое описание и содержимое.
    private func craft(_ manifest: BackupArchive.Manifest, payload: Data, magic: Data = BackupArchive.magic) throws -> URL {
        let json = try encode(manifest)
        var data = magic
        let length = UInt32(json.count).bigEndian
        data.append(withUnsafeBytes(of: length) { Data($0) })
        data.append(json)
        data.append(payload)
        let url = archiveURL()
        try data.write(to: url)
        return url
    }

    private func manifest(_ files: [BackupArchive.Entry]) -> BackupArchive.Manifest {
        BackupArchive.Manifest(
            format: BackupArchive.format,
            formatVersion: BackupArchive.formatVersion,
            schemaVersion: BackupArchive.currentSchemaVersion,
            storeName: StoreBackup.defaultStoreName,
            createdAt: Date(timeIntervalSince1970: 1_790_000_000),
            appVersion: nil,
            files: files
        )
    }

    private func entry(_ path: String, _ content: Data) -> BackupArchive.Entry {
        BackupArchive.Entry(path: path, size: Int64(content.count), sha256: sha(content))
    }

    private func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func assertRejected(
        _ url: URL,
        _ expected: BackupArchive.Failure,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let destination = root.appendingPathComponent("out-\(UUID().uuidString)", isDirectory: true)
        XCTAssertThrowsError(try BackupArchive.unpack(url, to: destination), file: file, line: line) { error in
            XCTAssertEqual(error as? BackupArchive.Failure, expected, file: file, line: line)
        }
        XCTAssertThrowsError(try BackupArchive.verify(url), file: file, line: line)
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path), "при ошибке папка не создаётся", file: file, line: line)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertFalse(leftovers.contains { $0.hasPrefix(".unpack-") }, "временная папка удалена", file: file, line: line)
    }

    // MARK: - Полный круг

    func testExportOfLiveStoreKeepsRecordsAndPhoto() throws {
        let (store, photo) = try makeStore()
        let exportDirectory = root.appendingPathComponent("Export", isDirectory: true)
        let archive = try BackupExport.export(storeURL: store, to: exportDirectory, now: Date(timeIntervalSince1970: 1_790_000_000))
        XCTAssertEqual(archive.pathExtension, "formabackup")

        let manifest = try BackupArchive.verify(archive)
        XCTAssertEqual(manifest.schemaVersion, "4.0.0")
        XCTAssertTrue(manifest.files.contains { $0.path.hasPrefix(".default_SUPPORT/") }, "фото попало в копию")
        XCTAssertFalse(manifest.files.contains { $0.path.hasSuffix("-wal") }, "снимок — один согласованный файл")

        let restored = root.appendingPathComponent("restored", isDirectory: true)
        try BackupArchive.unpack(archive, to: restored)
        try AppDatabase.validateBackup(restored)
        let context = ModelContext(try AppDatabase.makeContainer(
            configuration: ModelConfiguration(url: restored.appendingPathComponent(StoreBackup.defaultStoreName))))
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).map(\.weight), [104.2])
        XCTAssertEqual(try context.fetch(FetchDescriptor<ProgressPhoto>()).first?.imageData, photo)

        // Рабочая база не изменилась и открывается как раньше.
        let live = ModelContext(try AppDatabase.makeContainer(configuration: ModelConfiguration(url: store)))
        XCTAssertEqual(try live.fetch(FetchDescriptor<WeightEntry>()).count, 1)
        // Во временной папке остаётся только готовый файл.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: exportDirectory.path), [archive.lastPathComponent])
    }

    func testExportFailsWithoutStore() {
        let missing = root.appendingPathComponent("none/default.store")
        XCTAssertThrowsError(try BackupExport.export(storeURL: missing, to: root.appendingPathComponent("Export"))) {
            XCTAssertEqual($0 as? BackupExport.Failure, .missingStore)
        }
    }

    func testExportRefusesStoreThatFailsValidation() throws {
        let folder = root.appendingPathComponent("broken", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = folder.appendingPathComponent("default.store")
        try Data(repeating: 0x41, count: 4096).write(to: store)
        let exportDirectory = root.appendingPathComponent("Export", isDirectory: true)
        XCTAssertThrowsError(try BackupExport.export(storeURL: store, to: exportDirectory))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: exportDirectory.path)) ?? []
        XCTAssertFalse(left.contains { $0.hasSuffix(".formabackup") }, "непроверенный файл не отдаётся")
    }

    func testWriteSkipsForeignFilesAndUnpackRestoresExactly() throws {
        let folder = try makePlainFolder()
        let archive = archiveURL()
        try BackupArchive.write(folder: folder, to: archive)
        let paths = try BackupArchive.readManifest(of: archive).files.map(\.path)
        XCTAssertEqual(paths, ["default.store", "default.store-wal", ".default_SUPPORT/_EXTERNAL_DATA/ABC"])

        let out = root.appendingPathComponent("out", isDirectory: true)
        try BackupArchive.unpack(archive, to: out)
        XCTAssertEqual(try Data(contentsOf: out.appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA/ABC")), Data("photo".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.appendingPathComponent(".checked").path))
    }

    func testUnpackNeverOverwritesExistingFolder() throws {
        let archive = archiveURL()
        try BackupArchive.write(folder: try makePlainFolder(), to: archive)
        let existing = root.appendingPathComponent("existing", isDirectory: true)
        try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: existing.appendingPathComponent("default.store"))
        XCTAssertThrowsError(try BackupArchive.unpack(archive, to: existing)) {
            XCTAssertEqual($0 as? BackupArchive.Failure, .destinationExists)
        }
        XCTAssertEqual(try Data(contentsOf: existing.appendingPathComponent("default.store")), Data("keep".utf8))
    }

    // MARK: - Испорченные файлы

    func testRejectsFileThatIsNotBackup() throws {
        let url = archiveURL()
        try Data("PK\u{3}\u{4} just a zip".utf8).write(to: url)
        assertRejected(url, .notBackupFile)
        let wrongMagic = try craft(manifest([entry("default.store", Data("db".utf8))]), payload: Data("db".utf8), magic: Data("FORMABK9".utf8))
        assertRejected(wrongMagic, .notBackupFile)
    }

    func testRejectsNewerFormatAndOtherSchema() throws {
        let db = Data("db".utf8)
        var newer = manifest([entry("default.store", db)])
        newer.formatVersion = 2
        assertRejected(try craft(newer, payload: db), .unsupportedFormat(2))

        var otherSchema = manifest([entry("default.store", db)])
        otherSchema.schemaVersion = "9.0.0"
        assertRejected(try craft(otherSchema, payload: db), .unsupportedSchema("9.0.0"))
    }

    /// Архивы прежних версий схемы принимаются: при открытии база переносится в текущую версию.
    func testAcceptsArchiveOfPreviousSchemaVersion() throws {
        XCTAssertEqual(BackupArchive.supportedSchemaVersions, ["1.0.0", "2.0.0", "3.0.0", "4.0.0"])
        var old = manifest([entry("default.store", Data("db".utf8))])
        old.schemaVersion = "1.0.0"
        XCTAssertNoThrow(try BackupArchive.validate(old))
    }

    func testRejectsTamperedContent() throws {
        let db = Data("database".utf8)
        let url = try craft(manifest([entry("default.store", db)]), payload: Data("databasX".utf8))
        assertRejected(url, .checksumMismatch("default.store"))
    }

    func testRejectsTruncatedAndTrailingData() throws {
        let db = Data("database".utf8)
        let files = manifest([entry("default.store", db)])
        assertRejected(try craft(files, payload: db.prefix(4)), .sizeMismatch)
        assertRejected(try craft(files, payload: db + Data("extra".utf8)), .sizeMismatch)
    }

    func testRejectsUnsafePaths() throws {
        let db = Data("db".utf8)
        let photo = Data("x".utf8)
        let unsafe = [
            "../evil",
            "/etc/passwd",
            ".default_SUPPORT/../../evil",
            ".default_SUPPORT/./a",
            ".default_SUPPORT//a",
            "Documents/evil",
            "default.store/evil",
            ".default_SUPPORT",
            ".default_SUPPORT\\..\\evil",
            ".default_SUPPORT/a\u{0}b"
        ]
        for path in unsafe {
            let url = try craft(manifest([entry("default.store", db), entry(path, photo)]), payload: db + photo)
            assertRejected(url, .invalidManifest("path: \(path)"))
        }
    }

    func testRejectsDuplicatesMissingStoreAndBadChecksumFormat() throws {
        let db = Data("db".utf8)
        let photo = Data("x".utf8)
        let duplicate = manifest([
            entry("default.store", db), entry(".default_SUPPORT/A", photo), entry(".default_SUPPORT/a", photo)
        ])
        assertRejected(try craft(duplicate, payload: db + photo + photo), .invalidManifest("duplicate: .default_SUPPORT/a"))

        let noStore = manifest([entry("default.store-wal", db)])
        assertRejected(try craft(noStore, payload: db), .invalidManifest("no store file"))

        var badHash = manifest([entry("default.store", db)])
        badHash.files[0].sha256 = "nothex"
        assertRejected(try craft(badHash, payload: db), .invalidManifest("checksum: default.store"))

        var otherStore = manifest([entry("default.store", db)])
        otherStore.storeName = "../default.store"
        assertRejected(try craft(otherStore, payload: db), .invalidManifest("store name"))
    }

    func testRejectsFileUsedAsFolder() throws {
        let db = Data("db".utf8)
        let photo = Data("x".utf8)
        let clash = manifest([entry("default.store", db), entry(".default_SUPPORT/a", photo), entry(".default_SUPPORT/a/b", photo)])
        assertRejected(try craft(clash, payload: db + photo + photo), .invalidManifest("file used as folder: .default_SUPPORT/a"))
    }

    func testRejectsBrokenManifestJSON() throws {
        var data = BackupArchive.magic
        let json = Data("{not json".utf8)
        let length = UInt32(json.count).bigEndian
        data.append(withUnsafeBytes(of: length) { Data($0) })
        data.append(json)
        let url = archiveURL()
        try data.write(to: url)
        assertRejected(url, .invalidManifest("json"))
    }

    // MARK: - Согласованность базы и фото

    private func liveExternalFiles(of store: URL) -> [URL] {
        let folder = store.deletingLastPathComponent().appendingPathComponent(".default_SUPPORT/_EXTERNAL_DATA")
        return ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
    }

    func testSnapshotReferencesLargePhotoFileButNotSmallInlinePhoto() throws {
        let (store, _) = try makeStore()
        let snapshot = root.appendingPathComponent("snap-\(UUID().uuidString).store")
        try BackupExport.snapshot(of: store, to: snapshot)
        let references = try BackupExport.externalReferences(inStore: snapshot)
        XCTAssertEqual(references.count, 1, "крупное фото хранится отдельным файлом")
        XCTAssertEqual(Set(liveExternalFiles(of: store).map(\.lastPathComponent)), references)

        let (small, _) = try makeStore(photoBytes: 64)
        let smallSnapshot = root.appendingPathComponent("snap-\(UUID().uuidString).store")
        try BackupExport.snapshot(of: small, to: smallSnapshot)
        XCTAssertTrue(try BackupExport.externalReferences(inStore: smallSnapshot).isEmpty, "маленькое фото внутри базы")
    }

    func testExportRetriesWhenPhotoFileDisappearsBetweenSnapshotAndCopy() throws {
        let (store, photo) = try makeStore()
        let file = try XCTUnwrap(liveExternalFiles(of: store).first)
        let aside = root.appendingPathComponent("aside-\(UUID().uuidString)")
        var attempts: [Int] = []
        let archive = try BackupExport.export(storeURL: store, to: root.appendingPathComponent("Export"), now: Date(timeIntervalSince1970: 1_790_000_000)) { attempt in
            attempts.append(attempt)
            // Первая попытка: файл фото пропадает сразу после снимка (как при удалении в этот момент).
            if attempt == 1 { try FileManager.default.moveItem(at: file, to: aside) }
            if attempt == 2 { try FileManager.default.moveItem(at: aside, to: file) }
        }
        XCTAssertEqual(attempts, [1, 2], "несогласованный снимок не упакован, сделан новый")

        let restored = root.appendingPathComponent("restored-retry", isDirectory: true)
        try BackupArchive.unpack(archive, to: restored)
        let context = ModelContext(try AppDatabase.makeContainer(
            configuration: ModelConfiguration(url: restored.appendingPathComponent(StoreBackup.defaultStoreName))))
        XCTAssertEqual(try context.fetch(FetchDescriptor<ProgressPhoto>()).first?.imageData, photo)
    }

    func testExportFailsWhenPhotoFileStaysMissing() throws {
        let (store, _) = try makeStore()
        let file = try XCTUnwrap(liveExternalFiles(of: store).first)
        let exportDirectory = root.appendingPathComponent("Export-missing", isDirectory: true)
        XCTAssertThrowsError(try BackupExport.export(storeURL: store, to: exportDirectory) { attempt in
            if attempt == 1 { try FileManager.default.removeItem(at: file) }
        }) {
            XCTAssertEqual($0 as? BackupExport.Failure, .missingExternalData([file.lastPathComponent]))
        }
        let left = (try? FileManager.default.contentsOfDirectory(atPath: exportDirectory.path)) ?? []
        XCTAssertEqual(left, [], "ни файла копии, ни временной папки")
    }

    func testRejectsOversizedAndOverflowingTotals() throws {
        let db = Data("db".utf8)
        var huge = manifest([entry("default.store", db)])
        huge.files[0].size = BackupArchive.maxTotalSize + 1
        assertRejected(try craft(huge, payload: db), .invalidManifest("size: default.store"))

        var total = manifest([entry("default.store", db), entry(".default_SUPPORT/a", db)])
        total.files[0].size = BackupArchive.maxTotalSize
        total.files[1].size = BackupArchive.maxTotalSize
        assertRejected(try craft(total, payload: db + db), .invalidManifest("total size"))

        var overflow = manifest([entry("default.store", db)])
        overflow.files = (0..<3).map { BackupArchive.Entry(path: $0 == 0 ? "default.store" : ".default_SUPPORT/\($0)", size: .max, sha256: sha(db)) }
        XCTAssertEqual(BackupArchive.totalSize(of: overflow), .max, "сумма без переполнения")
        assertRejected(try craft(overflow, payload: db), .invalidManifest("size: default.store"))
    }
}
