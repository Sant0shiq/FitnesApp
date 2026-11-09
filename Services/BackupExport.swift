import Foundation
import OSLog
import SQLite3

/// Копия данных приложения в один файл `.formabackup`, который пользователь сохраняет в «Файлы».
///
/// Рабочая база в этот момент открыта, поэтому её файлы не копируются как есть
/// (часть записей может лежать в `-wal`). Вместо этого SQLite делает согласованный снимок
/// (`VACUUM INTO`) через отдельное соединение только для чтения: рабочая база не меняется.
/// К снимку добавляется папка внешних данных SwiftData (фото).
///
/// Перед упаковкой снимок проходит ту же проверку, что копии перед восстановлением
/// (`AppDatabase.validateBackup`), а готовый файл перечитывается целиком (`BackupArchive.verify`).
/// Если что-то не прошло, файл не отдаётся.
enum BackupExport {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "export")

    enum Failure: Error, Equatable {
        /// База только в памяти (превью, UI-тесты) — выгружать нечего.
        case inMemoryStore
        /// Файла базы нет.
        case missingStore
        /// SQLite не смогла сделать снимок.
        case snapshotFailed(String)
        /// Снимок ссылается на фото, которого нет среди скопированных файлов (данные менялись во время выгрузки).
        case missingExternalData([String])
    }

    /// Сколько раз пробовать сделать согласованный снимок, если фото менялись во время выгрузки.
    static let snapshotAttempts = 3

    /// Атрибуты `.externalStorage` схемы V1 (таблица и столбец SQLite). Новые такие атрибуты
    /// появятся только с новой версией схемы — тогда список дополняется (тест проверяет фото).
    static let externalStorageColumns: [(table: String, column: String)] = [("ZPROGRESSPHOTO", "ZIMAGEDATA")]

    /// Временная папка для выгрузки. Только файлы этого экрана, пользовательских данных здесь нет.
    static var defaultDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
    }

    /// Имя файла: «Forma-backup-2026-11-09-1430.formabackup» (локальное время).
    static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let stamp = String(
            format: "%04d-%02d-%02d-%02d%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0
        )
        return "Forma-backup-\(stamp).\(BackupArchive.fileExtension)"
    }

    /// Делает проверенный файл копии и возвращает его адрес во временной папке.
    /// Прежние выгрузки из этой папки удаляются.
    static func export(
        storeURL: URL,
        to directory: URL = defaultDirectory,
        now: Date = .now,
        fileManager: FileManager = .default,
        afterSnapshot: ((Int) throws -> Void)? = nil
    ) throws -> URL {
        guard fileManager.fileExists(atPath: storeURL.path) else { throw Failure.missingStore }
        let storeName = storeURL.lastPathComponent
        try? fileManager.removeItem(at: directory)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let staging = directory.appendingPathComponent("staging-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: staging) }
        try makeConsistentSnapshot(of: storeURL, in: staging, fileManager: fileManager, afterSnapshot: afterSnapshot)
        try AppDatabase.validateBackup(staging, storeName: storeName)

        let archive = directory.appendingPathComponent(fileName(for: now))
        do {
            try BackupArchive.write(folder: staging, storeName: storeName, to: archive, now: now, fileManager: fileManager)
            try BackupArchive.verify(archive)
        } catch {
            try? fileManager.removeItem(at: archive)
            throw error
        }
        logger.info("Backup exported: \(archive.lastPathComponent, privacy: .public)")
        return archive
    }

    /// Снимок базы и копия внешних данных, согласованные между собой.
    ///
    /// SQLite-снимок — одна точка во времени, а папку фото копируем после него. Фото, добавленное позже,
    /// лишь лишний файл. Опасно фото, удалённое между шагами: снимок ссылается на него, а файла уже нет.
    /// Поэтому после копирования каждая ссылка снимка на внешний файл проверяется; если чего-то нет,
    /// снимок делается заново (данные успели измениться), после `snapshotAttempts` попыток — ошибка.
    static func makeConsistentSnapshot(
        of storeURL: URL,
        in staging: URL,
        fileManager: FileManager = .default,
        afterSnapshot: ((Int) throws -> Void)? = nil
    ) throws {
        let storeName = storeURL.lastPathComponent
        let support = StoreBackup.storeItems(for: storeURL)[3]
        var missing: [String] = []
        for attempt in 1...snapshotAttempts {
            try? fileManager.removeItem(at: staging)
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            let snapshotURL = staging.appendingPathComponent(storeName)
            try snapshot(of: storeURL, to: snapshotURL)
            try afterSnapshot?(attempt)
            if fileManager.fileExists(atPath: support.path) {
                try fileManager.copyItem(at: support, to: staging.appendingPathComponent(support.lastPathComponent))
            }
            let external = staging.appendingPathComponent(support.lastPathComponent).appendingPathComponent("_EXTERNAL_DATA")
            missing = try externalReferences(inStore: snapshotURL)
                .filter { !fileManager.fileExists(atPath: external.appendingPathComponent($0).path) }
                .sorted()
            if missing.isEmpty { return }
            logger.notice("Export attempt \(attempt): \(missing.count) external files changed, retrying")
        }
        throw Failure.missingExternalData(missing)
    }

    /// Имена внешних файлов, на которые ссылается база (Core Data хранит в столбце либо сами данные
    /// с меткой 1, либо метку 2 и имя файла в `_EXTERNAL_DATA`).
    static func externalReferences(inStore storeURL: URL) throws -> Set<String> {
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(storeURL.path, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard opened == SQLITE_OK, let db else { throw Failure.snapshotFailed("open: \(opened)") }
        var names = Set<String>()
        for (table, column) in externalStorageColumns {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT \(column) FROM \(table)", -1, &statement, nil) == SQLITE_OK else {
                throw Failure.snapshotFailed(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { break }
                guard step == SQLITE_ROW else { throw Failure.snapshotFailed(String(cString: sqlite3_errmsg(db))) }
                let count = Int(sqlite3_column_bytes(statement, 0))
                guard count > 1, let bytes = sqlite3_column_blob(statement, 0) else { continue }
                let blob = Data(bytes: bytes, count: count)
                guard blob.first == 2 else { continue }   // 1 — данные внутри базы
                let name = String(decoding: blob.dropFirst(), as: UTF8.self)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\u{0}").union(.whitespacesAndNewlines))
                if !name.isEmpty { names.insert(name) }
            }
        }
        return names
    }

    /// Согласованный снимок базы SQLite одним файлом (вместе с содержимым `-wal`).
    static func snapshot(of storeURL: URL, to destination: URL) throws {
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(storeURL.path, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard opened == SQLITE_OK, let db else { throw Failure.snapshotFailed("open: \(opened)") }
        sqlite3_busy_timeout(db, 5_000)

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "VACUUM INTO ?", -1, &statement, nil) == SQLITE_OK else {
            throw Failure.snapshotFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, destination.path, -1, transient)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw Failure.snapshotFailed(String(cString: sqlite3_errmsg(db)))
        }
    }
}
