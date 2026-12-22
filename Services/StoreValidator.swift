import Foundation
import SQLite3

/// Полная проверка папки с копией базы: перед восстановлением и перед отметкой «Проверена».
///
/// Сама копия не меняется: проверяется её временный дубликат (SQLite и SwiftData при открытии
/// могут записывать в `-wal`/`-shm` и мигрировать файл).
enum StoreValidator {
    enum Failure: Error, Equatable {
        /// Нет файла базы с ожидаемым именем.
        case missingStore
        /// Файл базы пустой.
        case emptyStore
        /// Файл не является базой SQLite.
        case notSQLite
        /// SQLite нашла повреждения или файл не читается.
        case corrupted(String)
        /// В базе нет таблиц SwiftData — это не база приложения.
        case notAppStore
        /// В базе есть сущности, которых нет в схеме приложения.
        case unknownEntities([String])
        /// База ссылается на файлы фото (`.externalStorage`), которых нет в папке внешних данных.
        case missingExternalData([String])
    }

    /// Атрибуты `.externalStorage` схемы V1 (таблица и столбец SQLite). Новые такие атрибуты
    /// появятся только с новой версией схемы — тогда список дополняется (тест проверяет фото).
    static let externalStorageColumns: [(table: String, column: String)] = [("ZPROGRESSPHOTO", "ZIMAGEDATA")]

    private static let sqliteHeader = Data("SQLite format 3\u{0}".utf8)
    /// Служебные сущности истории изменений Core Data: SwiftData включает её в каждой базе.
    private static let historyEntities: Set<String> = ["CHANGE", "TRANSACTION", "TRANSACTIONSTRING"]

    /// - Parameters:
    ///   - knownEntities: имена сущностей схемы приложения.
    ///   - open: открывает дубликат базы ожидаемой схемой и читает записи; ошибка — копия не годится.
    static func validate(
        folder: URL,
        storeName: String,
        knownEntities: Set<String>,
        fileManager: FileManager = .default,
        open: (URL) throws -> Void
    ) throws {
        let store = folder.appendingPathComponent(storeName)
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: store.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            throw Failure.missingStore
        }
        let size = (try fileManager.attributesOfItem(atPath: store.path)[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0 else { throw Failure.emptyStore }
        guard try hasSQLiteHeader(store) else { throw Failure.notSQLite }

        let scratch = fileManager.temporaryDirectory
            .appendingPathComponent("store-check-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: scratch) }
        for item in StoreBackup.storeItems(for: store) where fileManager.fileExists(atPath: item.path) {
            try fileManager.copyItem(at: item, to: scratch.appendingPathComponent(item.lastPathComponent))
        }
        let copy = scratch.appendingPathComponent(storeName)
        try checkSQLite(at: copy, knownEntities: knownEntities, fileManager: fileManager)
        try open(copy)
    }

    private static func hasSQLiteHeader(_ url: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: sqliteHeader.count) == sqliteHeader
    }

    /// Целостность SQLite и состав сущностей (таблица `Z_PRIMARYKEY`, которую ведёт SwiftData/Core Data).
    private static func checkSQLite(at url: URL, knownEntities: Set<String>, fileManager: FileManager) throws {
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil)
        defer { sqlite3_close(db) }
        guard opened == SQLITE_OK, let db else { throw Failure.corrupted("open: \(opened)") }

        let integrity = try rows(db, "PRAGMA integrity_check")
        guard integrity == ["ok"] else {
            throw Failure.corrupted(integrity.prefix(3).joined(separator: "; "))
        }
        let entities: [String]
        do {
            entities = try rows(db, "SELECT Z_NAME FROM Z_PRIMARYKEY")
        } catch {
            throw Failure.notAppStore
        }
        let appEntities = entities.filter { !historyEntities.contains($0) }
        guard !appEntities.isEmpty else { throw Failure.notAppStore }
        let unknown = appEntities.filter { !knownEntities.contains($0) }
        guard unknown.isEmpty else { throw Failure.unknownEntities(unknown.sorted()) }

        // Фото: чтение записей через SwiftData не загружает внешние данные, поэтому их наличие
        // проверяется отдельно. Соединение открыто на копии вместе с `-wal`, значит ссылки
        // из ещё не перенесённых в основной файл транзакций тоже учтены.
        let external = StoreBackup.storeItems(for: url)[3].appendingPathComponent("_EXTERNAL_DATA")
        let missing = try externalReferences(db).filter {
            !fileManager.fileExists(atPath: external.appendingPathComponent($0).path)
        }
        guard missing.isEmpty else { throw Failure.missingExternalData(missing.sorted()) }
    }

    /// Имена внешних файлов, на которые ссылается база. Только для чтения; для базы в режиме WAL
    /// без `-shm` используйте копию (как в `validate`).
    static func externalReferences(inStore url: URL) throws -> Set<String> {
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard opened == SQLITE_OK, let db else { throw Failure.corrupted("open: \(opened)") }
        return try externalReferences(db)
    }

    /// Core Data хранит в столбце `.externalStorage` либо сами данные с меткой 1,
    /// либо метку 2 и имя файла в `_EXTERNAL_DATA` (проверено тестом на настоящей базе).
    private static func externalReferences(_ db: OpaquePointer) throws -> Set<String> {
        let tables = Set(try rows(db, "SELECT name FROM sqlite_master WHERE type = 'table'"))
        var names = Set<String>()
        for (table, column) in externalStorageColumns where tables.contains(table) {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT \(column) FROM \(table)", -1, &statement, nil) == SQLITE_OK else {
                sqlite3_finalize(statement)
                throw Failure.corrupted(String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { break }
                guard step == SQLITE_ROW else { throw Failure.corrupted(String(cString: sqlite3_errmsg(db))) }
                let count = Int(sqlite3_column_bytes(statement, 0))
                guard count > 1, let bytes = sqlite3_column_blob(statement, 0) else { continue }
                let blob = Data(bytes: bytes, count: count)
                guard blob.first == 2 else { continue }   // 1 — данные внутри базы
                let name = String(decoding: blob.dropFirst(), as: UTF8.self)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\u{0}").union(.whitespacesAndNewlines))
                // Имя файла, не путь: иначе ссылка могла бы указать за пределы папки.
                guard !name.isEmpty, !name.contains("/"), name != "..", name != "." else {
                    throw Failure.corrupted("external reference")
                }
                names.insert(name)
            }
        }
        return names
    }

    private static func rows(_ db: OpaquePointer, _ sql: String) throws -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            sqlite3_finalize(statement)
            throw Failure.corrupted(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        var result: [String] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_ROW {
                if let text = sqlite3_column_text(statement, 0) {
                    result.append(String(cString: text))
                }
            } else if step == SQLITE_DONE {
                return result
            } else {
                throw Failure.corrupted(String(cString: sqlite3_errmsg(db)))
            }
        }
    }
}
