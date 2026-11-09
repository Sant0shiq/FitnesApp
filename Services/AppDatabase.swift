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

    /// Итог восстановления из копии, выполненного при этом запуске.
    struct RestoreResult: Equatable {
        /// Папка, из которой восстанавливали.
        let source: URL
        let succeeded: Bool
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

    /// Если пользователь попросил восстановить данные, база сначала восстанавливается из копии.
    /// Перед открытием файла на диске делается резервная копия (не чаще раза в сутки).
    /// Копия помечается проверенной только после успешного открытия базы.
    static func open(configuration: ModelConfiguration, backupsDirectory: URL?, now: Date = .now) -> Result<ModelContainer, Error> {
        var backup: URL?
        if let backupsDirectory {
            lastRestore = restoreIfRequested(storeURL: configuration.url, backupsDirectory: backupsDirectory, now: now)
            backup = StoreBackup.backupIfNeeded(storeURL: configuration.url, backupsDirectory: backupsDirectory, now: now)
        }
        do {
            let container = try makeContainer(configuration: configuration)
            if let backupsDirectory {
                StoreBackup.storeOpened(backup: backup, backupsDirectory: backupsDirectory)
            }
            return .success(container)
        } catch {
            logger.fault("Store failed to open: \(String(describing: error), privacy: .public)")
            return .failure(error)
        }
    }

    /// Восстанавливает базу из резервной копии. Вызывать только до открытия базы.
    /// Восстановленная база проверяется открытием по текущей схеме; если она не открывается,
    /// прежняя база возвращается на место. Прежняя база сохраняется в папке `replaced-…`.
    @discardableResult
    static func restore(from backup: URL, storeURL: URL, now: Date = .now) throws -> URL {
        try StoreBackup.restore(from: backup, to: storeURL, now: now) { url in
            _ = try makeContainer(configuration: ModelConfiguration(url: url))
        }
    }

    /// Выполняет восстановление, о котором попросили на экране «Резервные копии».
    /// Просьба убирается до попытки: неудачное восстановление не повторяется при каждом запуске,
    /// а текущая база при неудаче остаётся на месте.
    static func restoreIfRequested(storeURL: URL, backupsDirectory: URL, now: Date) -> RestoreResult? {
        guard StoreBackup.hasRestoreRequest(in: backupsDirectory) else { return nil }
        let requested = StoreBackup.requestedRestore(in: backupsDirectory)
        StoreBackup.cancelRestoreRequest(backupsDirectory: backupsDirectory)
        guard let requested else {
            logger.error("Restore request unreadable, ignored")
            return nil
        }
        do {
            try restore(from: requested, storeURL: storeURL, now: now)
            return RestoreResult(source: requested, succeeded: true)
        } catch {
            logger.error("Requested restore failed: \(String(describing: error), privacy: .public)")
            return RestoreResult(source: requested, succeeded: false)
        }
    }
}
