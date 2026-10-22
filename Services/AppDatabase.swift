import Foundation
import OSLog
import SwiftData

/// Открытие базы приложения.
///
/// Используется тот же файл, что и до появления версии схемы (`default.store`), поэтому
/// установленная база открывается без потерь. Ошибка открытия не роняет приложение
/// и никогда не приводит к удалению или пересозданию файла базы.
enum AppDatabase {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "database")

    /// Итог восстановления из копии при этом запуске.
    struct RestoreResult: Equatable {
        enum Outcome: Equatable {
            /// Данные восстановлены из копии.
            case restored
            /// Копия не прошла проверку или восстановление не удалось; данные прежние.
            case failed
            /// Просьбу не удалось удалить, поэтому восстановление не выполнялось; данные прежние.
            case requestNotRemoved
            /// Прошлое восстановление прервалось; прежние данные возвращены на место.
            case interruptedAndRolledBack
        }

        /// Папка, из которой восстанавливали (nil — неизвестна).
        let source: URL?
        let outcome: Outcome
        var succeeded: Bool { outcome == .restored }
    }

    /// nil — при этом запуске восстановления не было. Показывается на экране «Резервные копии».
    private(set) static var lastRestore: RestoreResult?

    /// Хранилище по умолчанию: файл в Application Support или память (для UI-тестов).
    static func defaultConfiguration(inMemory: Bool) -> ModelConfiguration {
        ModelConfiguration(isStoredInMemoryOnly: inMemory)
    }

    /// Открывает базу по версионированной схеме с планом миграций.
    static func makeContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self),
            migrationPlan: AppMigrationPlan.self,
            configurations: configuration
        )
    }

    /// Открывает базу приложения; при ошибке пишет её в лог и возвращает её для экрана ошибки.
    static func open(inMemory: Bool) -> Result<ModelContainer, Error> {
        let configuration = defaultConfiguration(inMemory: inMemory)
        if inMemory {
            return open(configuration: configuration, backupsDirectory: nil)
        }
        return open(configuration: configuration, backupsDirectory: StoreBackup.defaultDirectory)
    }

    /// Порядок при запуске (до открытия базы):
    /// 1. если прошлое восстановление прервалось — прежняя база возвращается на место;
    /// 2. если пользователь попросил восстановить данные — восстановление из копии;
    /// 3. резервная копия (не чаще раза в сутки) и её проверка: «Проверена» ставится,
    ///    только если сама копия открылась по схеме и все записи прочитались.
    static func open(configuration: ModelConfiguration, backupsDirectory: URL?, now: Date = .now) -> Result<ModelContainer, Error> {
        if let backupsDirectory {
            lastRestore = nil
            do {
                if try StoreBackup.recoverInterruptedRestore(
                    storeURL: configuration.url, backupsDirectory: backupsDirectory) == .rolledBack {
                    lastRestore = RestoreResult(source: nil, outcome: .interruptedAndRolledBack)
                }
            } catch {
                // Базу не открываем: на месте недостающих файлов SwiftData создала бы пустую.
                logger.fault("Interrupted restore not recovered: \(String(describing: error), privacy: .public)")
                return .failure(error)
            }
            if let result = restoreIfRequested(storeURL: configuration.url, backupsDirectory: backupsDirectory, now: now) {
                lastRestore = result
            }
            if let backup = StoreBackup.backupIfNeeded(
                storeURL: configuration.url, backupsDirectory: backupsDirectory, now: now) {
                verify(backup, storeName: configuration.url.lastPathComponent)
            }
            StoreBackup.pruneOldBackups(in: backupsDirectory)
        }
        do {
            return .success(try makeContainer(configuration: configuration))
        } catch {
            logger.fault("Store failed to open: \(String(describing: error), privacy: .public)")
            return .failure(error)
        }
    }

    /// Восстанавливает базу из резервной копии. Вызывать только до открытия базы.
    /// Сначала копия проверяется полностью (без изменений в ней); при ошибке текущая база не трогается.
    /// Восстановленная база ещё раз открывается и читается; если не вышло, прежняя возвращается на место.
    /// Прежняя база сохраняется в папке `replaced-…`.
    @discardableResult
    static func restore(
        from backup: URL, storeURL: URL, now: Date = .now, fileManager: FileManager = .default
    ) throws -> URL {
        try validateBackup(backup, storeName: storeURL.lastPathComponent)
        return try StoreBackup.restore(from: backup, to: storeURL, now: now, fileManager: fileManager) { url in
            try readAllRecords(at: url)
        }
    }

    /// Выполняет восстановление, о котором попросили на экране «Резервные копии».
    /// Просьба удаляется до попытки, и если удалить её не удалось, восстановление не выполняется:
    /// иначе оно повторилось бы при следующем запуске и стёрло записи, сделанные после него.
    static func restoreIfRequested(
        storeURL: URL, backupsDirectory: URL, now: Date, fileManager: FileManager = .default
    ) -> RestoreResult? {
        guard StoreBackup.hasRestoreRequest(in: backupsDirectory, fileManager: fileManager) else { return nil }
        let requested = StoreBackup.requestedRestore(in: backupsDirectory)
        do {
            try StoreBackup.removeRestoreRequest(backupsDirectory: backupsDirectory, fileManager: fileManager)
        } catch {
            logger.fault("Restore request not removed, restore skipped: \(String(describing: error), privacy: .public)")
            return RestoreResult(source: requested, outcome: .requestNotRemoved)
        }
        guard let requested else {
            logger.error("Restore request unreadable, ignored")
            return nil
        }
        do {
            try restore(from: requested, storeURL: storeURL, now: now, fileManager: fileManager)
            return RestoreResult(source: requested, outcome: .restored)
        } catch {
            logger.error("Requested restore failed: \(String(describing: error), privacy: .public)")
            return RestoreResult(source: requested, outcome: .failed)
        }
    }

    // MARK: - Проверка копий

    /// Имена сущностей схемы V1 — других в копии быть не должно.
    static var entityNames: Set<String> {
        Set(Schema(versionedSchema: SchemaV1.self).entities.map(\.name))
    }

    /// Полная проверка папки с копией: точное имя файла, SQLite-целостность, сущности схемы,
    /// открытие по SchemaV1 и чтение всех записей. Проверяется временный дубликат, копия не меняется.
    static func validateBackup(_ folder: URL, storeName: String = StoreBackup.defaultStoreName) throws {
        try StoreValidator.validate(folder: folder, storeName: storeName, knownEntities: entityNames) { url in
            try readAllRecords(at: url)
        }
    }

    /// Проверяет копию и только при успехе помечает её «Проверена».
    @discardableResult
    static func verify(_ backup: URL, storeName: String = StoreBackup.defaultStoreName) -> Bool {
        do {
            try validateBackup(backup, storeName: storeName)
        } catch {
            logger.error("Backup check failed for \(backup.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
        return StoreBackup.markVerified(backup)
    }

    /// Открывает базу по схеме и читает все записи всех моделей.
    static func readAllRecords(at url: URL) throws {
        let context = ModelContext(try makeContainer(configuration: ModelConfiguration(url: url)))
        for model in SchemaV1.models {
            _ = try fetchAll(model, in: context)
        }
    }

    private static func fetchAll<Model: PersistentModel>(_ type: Model.Type, in context: ModelContext) throws -> Int {
        try context.fetch(FetchDescriptor<Model>()).count
    }
}
