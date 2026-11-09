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
    }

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
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: storeURL.path) else { throw Failure.missingStore }
        let storeName = storeURL.lastPathComponent
        try? fileManager.removeItem(at: directory)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let staging = directory.appendingPathComponent("staging-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: staging) }

        try snapshot(of: storeURL, to: staging.appendingPathComponent(storeName))
        // Внешние данные (фото) — после снимка: всё, на что он ссылается, уже лежит в папке.
        let support = StoreBackup.storeItems(for: storeURL)[3]
        if fileManager.fileExists(atPath: support.path) {
            try fileManager.copyItem(at: support, to: staging.appendingPathComponent(support.lastPathComponent))
        }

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
