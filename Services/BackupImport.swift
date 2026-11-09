import Foundation
import OSLog

/// Загрузка копии из файла `.formabackup` («Файлы») в список копий на iPhone.
///
/// Сама загрузка ничего не меняет в рабочей базе. Файл проверяется полностью:
/// формат, версия, схема, безопасность путей, размеры и SHA-256 (`BackupArchive.unpack`),
/// затем распакованная база — той же проверкой, что любая копия перед восстановлением
/// (`AppDatabase.validateBackup`: целостность SQLite, сущности схемы, открытие и чтение всех записей).
/// Только прошедшая всё копия попадает в `imported-…` с отметкой «Проверена».
///
/// Восстановление из неё — отдельный шаг после явного подтверждения пользователя: просьба
/// `StoreBackup.requestRestore`, затем при следующем запуске обычное восстановление с журналом
/// и откатом. Текущая база при этом не удаляется, а откладывается в `replaced-…`.
enum BackupImport {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "import")

    struct Imported: Equatable {
        let folder: URL
        let createdAt: Date
    }

    /// Проверяет файл и кладёт копию в `backupsDirectory`. Тот же файл повторно не распаковывается.
    static func importArchive(
        _ archive: URL,
        backupsDirectory: URL = StoreBackup.defaultDirectory,
        fileManager: FileManager = .default
    ) throws -> Imported {
        // Быстрый отказ чужому или испорченному файлу до распаковки.
        let manifest = try BackupArchive.readManifest(of: archive)
        try fileManager.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        removeUnpackLeftovers(in: backupsDirectory, fileManager: fileManager)

        let folder = StoreBackup.importedFolder(createdAt: manifest.createdAt, in: backupsDirectory)
        if fileManager.fileExists(atPath: folder.path) {
            // Эта копия уже загружена и проверена — второй экземпляр не нужен.
            if StoreBackup.isVerified(folder, fileManager: fileManager) {
                return Imported(folder: folder, createdAt: manifest.createdAt)
            }
            // Непроверенная папка с таким именем сюда попасть не могла; её не трогаем.
            throw BackupArchive.Failure.destinationExists
        }

        try BackupArchive.unpack(archive, to: folder, fileManager: fileManager)
        do {
            try AppDatabase.validateBackup(folder, storeName: manifest.storeName)
            guard StoreBackup.markVerified(folder, fileManager: fileManager) else { throw CocoaError(.fileWriteUnknown) }
        } catch {
            // Папку создала эта загрузка, и копия не годится — убираем её целиком.
            try? fileManager.removeItem(at: folder)
            throw error
        }
        logger.info("Backup imported: \(folder.lastPathComponent, privacy: .public)")
        return Imported(folder: folder, createdAt: manifest.createdAt)
    }

    /// Временные папки распаковки, оставшиеся после прерванной загрузки.
    private static func removeUnpackLeftovers(in directory: URL, fileManager: FileManager) {
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(".unpack-") {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }
}
