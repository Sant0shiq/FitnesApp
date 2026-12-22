import CoreData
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

    /// Открывает базу по текущей версии схемы с планом миграций (V1 → V2).
    /// Если SwiftData не узнала версию установленной базы, пробует автоматическую лёгкую миграцию
    /// без плана: в V2 только добавления, поэтому её достаточно. Ни один из путей не удаляет данные:
    /// при неудаче возвращается первая ошибка, и приложение показывает экран ошибки, не трогая файл.
    static func makeContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        let schema = Schema(versionedSchema: AppSchema.Current.self)
        do {
            return try ModelContainer(for: schema, migrationPlan: AppMigrationPlan.self, configurations: configuration)
        } catch {
            logger.error("Staged migration failed, trying inferred: \(String(describing: error), privacy: .public)")
            do {
                return try ModelContainer(for: schema, configurations: configuration)
            } catch let fallbackError {
                logger.fault("Inferred migration failed too: \(String(describing: fallbackError), privacy: .public)")
                throw error
            }
        }
    }

    /// Имена сущностей, под которые записана база на диске (из метаданных Core Data, без открытия).
    /// nil — файла нет или метаданные не читаются.
    static func storedEntityNames(at storeURL: URL, fileManager: FileManager = .default) -> Set<String>? {
        guard fileManager.fileExists(atPath: storeURL.path) else { return nil }
        guard let metadata = try? NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: storeURL, options: nil),
              let hashes = metadata[NSStoreModelVersionHashesKey] as? [String: Any] else { return nil }
        return Set(hashes.keys)
    }

    /// true — база на диске ещё в старой версии схемы и при открытии будет перенесена.
    /// Тогда перед открытием делается внеочередная резервная копия.
    static func storeNeedsMigration(at storeURL: URL) -> Bool {
        guard let stored = storedEntityNames(at: storeURL) else { return false }
        return !entityNames.isSubset(of: stored)
    }

    /// Единственный экземпляр базы на процесс: им пользуются и экраны, и команды Siri.
    /// Открывается один раз (вместе с копией и проверкой при запуске), повторно не открывается.
    static let shared: Result<ModelContainer, Error> = open(
        inMemory: ProcessInfo.processInfo.arguments.contains("-ui-testing")
    )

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
            // База в старой версии схемы — копия перед миграцией, даже если сегодня копия уже была.
            let migrating = storeNeedsMigration(at: configuration.url)
            if migrating {
                logger.info("Store needs migration to schema \(AppSchema.Current.versionIdentifier.major), forcing backup")
            }
            if let backup = StoreBackup.backupIfNeeded(
                storeURL: configuration.url, backupsDirectory: backupsDirectory, now: now, force: migrating) {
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

    /// Имена сущностей текущей схемы — других в копии быть не должно.
    /// Копии старой версии содержат лишь часть из них и тоже проходят проверку.
    static var entityNames: Set<String> {
        Set(Schema(versionedSchema: AppSchema.Current.self).entities.map(\.name))
    }

    /// Полная проверка папки с копией: точное имя файла, SQLite-целостность, сущности схемы,
    /// открытие по текущей схеме (с миграцией временного дубликата) и чтение всех записей. Проверяется временный дубликат, копия не меняется.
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
        for model in AppSchema.Current.models {
            _ = try fetchAll(model, in: context)
        }
    }

    private static func fetchAll<Model: PersistentModel>(_ type: Model.Type, in context: ModelContext) throws -> Int {
        try context.fetch(FetchDescriptor<Model>()).count
    }
}
