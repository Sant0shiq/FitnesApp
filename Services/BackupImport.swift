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
    ///
    /// Итоговая папка `imported-…` появляется только после всех проверок и уже с отметкой «Проверена»:
    /// распаковка и проверка идут во временной `.importing-…`, затем одно переименование.
    /// Прерванная загрузка оставляет только `.importing-…` — она убирается при следующей загрузке
    /// (это всегда наш собственный незаконченный дубликат файла, который у пользователя остаётся).
    /// - afterUnpack: для тестов — вызывается после распаковки, до проверки базы.
    static func importArchive(
        _ archive: URL,
        backupsDirectory: URL = StoreBackup.defaultDirectory,
        fileManager: FileManager = .default,
        afterUnpack: ((URL) throws -> Void)? = nil
    ) throws -> Imported {
        // Быстрый отказ чужому или испорченному файлу до распаковки.
        let (manifest, contentID) = try BackupArchive.readHeader(of: archive)
        try fileManager.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        removeLeftovers(in: backupsDirectory, fileManager: fileManager)

        // Папка определяется содержимым, а не только датой: другая копия с той же датой
        // никогда не подменит уже загруженную.
        let folder = StoreBackup.importedFolder(createdAt: manifest.createdAt, contentID: contentID, in: backupsDirectory)
        if fileManager.fileExists(atPath: folder.path) {
            return try reuseExisting(folder, for: archive, manifest: manifest, fileManager: fileManager)
        }

        try ensureFreeSpace(for: manifest, in: backupsDirectory)
        let staging = backupsDirectory.appendingPathComponent(stagingPrefix + UUID().uuidString, isDirectory: true)
        do {
            let unpacked = try BackupArchive.unpack(archive, to: staging, fileManager: fileManager)
            // Файл могли подменить между чтением описания и распаковкой: имя папки должно описывать её содержимое.
            guard unpacked == manifest else { throw BackupArchive.Failure.invalidManifest("changed during import") }
            try afterUnpack?(staging)
            try AppDatabase.validateBackup(staging, storeName: manifest.storeName)
            guard StoreBackup.markVerified(staging, fileManager: fileManager) else { throw CocoaError(.fileWriteUnknown) }
            try fileManager.moveItem(at: staging, to: folder)
        } catch {
            // Временную папку создала эта загрузка — убираем её целиком.
            try? fileManager.removeItem(at: staging)
            throw error
        }
        logger.info("Backup imported: \(folder.lastPathComponent, privacy: .public)")
        return Imported(folder: folder, createdAt: manifest.createdAt)
    }

    /// Папка с этим отпечатком уже есть. Выбранный файл всё равно проверяется целиком:
    /// успех возвращается только для исправного файла.
    private static func reuseExisting(
        _ folder: URL, for archive: URL, manifest: BackupArchive.Manifest, fileManager: FileManager
    ) throws -> Imported {
        let verified = try BackupArchive.verify(archive)
        guard verified == manifest else { throw BackupArchive.Failure.invalidManifest("changed during import") }
        if StoreBackup.isVerified(folder, fileManager: fileManager) {
            return Imported(folder: folder, createdAt: manifest.createdAt)
        }
        // Папка без отметки (например, загрузка прежней версией прервалась после распаковки).
        // Её не удаляем: доводим до конца, только если содержимое в точности совпадает с исправным файлом
        // и проходит полную проверку базы; иначе — ошибка, папка остаётся как есть и не помечается.
        guard BackupArchive.folderMatches(folder, manifest: manifest, fileManager: fileManager) else {
            throw Failure.unfinishedImportDiffers(folder.lastPathComponent)
        }
        try AppDatabase.validateBackup(folder, storeName: manifest.storeName)
        guard StoreBackup.markVerified(folder, fileManager: fileManager) else { throw CocoaError(.fileWriteUnknown) }
        logger.info("Unfinished import completed: \(folder.lastPathComponent, privacy: .public)")
        return Imported(folder: folder, createdAt: manifest.createdAt)
    }

    static let stagingPrefix = ".importing-"

    enum Failure: Error, Equatable {
        /// На iPhone не хватит места: распакованная копия и её проверка требуют свободного места.
        case notEnoughSpace(needed: Int64)
        /// Незавершённая загрузка с таким же отпечатком, но другим содержимым: не трогаем её.
        case unfinishedImportDiffers(String)
    }

    /// Нужно место на распаковку и на временный дубликат для проверки (×2), плюс запас 100 МБ.
    private static func ensureFreeSpace(for manifest: BackupArchive.Manifest, in directory: URL) throws {
        let payload = BackupArchive.totalSize(of: manifest)
        let (doubled, overflow) = payload.multipliedReportingOverflow(by: 2)
        let needed = overflow ? Int64.max : doubled &+ 100 * 1024 * 1024
        let values = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        // Если система не сообщила свободное место, не мешаем: распаковка сама остановится на ошибке записи.
        guard let available = values?.volumeAvailableCapacityForImportantUsage else { return }
        guard available >= needed else { throw Failure.notEnoughSpace(needed: needed) }
    }

    /// Временные папки прерванных загрузок (`.importing-…`, `.unpack-…`) — только наши собственные.
    private static func removeLeftovers(in directory: URL, fileManager: FileManager) {
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(stagingPrefix) || name.hasPrefix(".unpack-") {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }
}
