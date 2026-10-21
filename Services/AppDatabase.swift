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
        do {
            return .success(try makeContainer(configuration: defaultConfiguration(inMemory: inMemory)))
        } catch {
            logger.fault("Store failed to open: \(String(describing: error), privacy: .public)")
            return .failure(error)
        }
    }
}
