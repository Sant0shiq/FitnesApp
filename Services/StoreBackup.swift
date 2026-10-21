import Foundation
import OSLog

/// Резервные копии файла базы на самом iPhone.
///
/// Копия делается при запуске, ДО открытия базы (файл в этот момент не используется),
/// не чаще раза в `minimumInterval`. Копируются файл SQLite и его служебные файлы `-wal`, `-shm`.
/// Хранятся `keep` последних копий в Application Support/Backups; удаляются только старые копии,
/// сама база не трогается. Ошибка копирования пишется в лог и не мешает открыть приложение.
enum StoreBackup {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "backup")
    static let minimumInterval: TimeInterval = 24 * 60 * 60
    static let keep = 3
    private static let suffixes = ["", "-wal", "-shm"]
    private static let prefix = "backup-"

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Backups", isDirectory: true)
    }

    /// Возвращает папку новой копии или nil, если копия не нужна или не удалась.
    @discardableResult
    static func backupIfNeeded(
        storeURL: URL,
        backupsDirectory: URL = defaultDirectory,
        now: Date = .now,
        fileManager: FileManager = .default
    ) -> URL? {
        guard fileManager.fileExists(atPath: storeURL.path) else { return nil }   // первый запуск
        let existing: [(url: URL, date: Date)]
        do {
            existing = try backups(in: backupsDirectory, fileManager: fileManager)
        } catch {
            logger.error("Store backup skipped: \(String(describing: error), privacy: .public)")
            return nil
        }
        // Если часы перевели назад (возраст < 0), копию всё равно делаем.
        if let latest = existing.last {
            let age = now.timeIntervalSince(latest.date)
            if age >= 0 && age < minimumInterval { return nil }
        }
        let folder = backupsDirectory.appendingPathComponent(prefix + stamp(now), isDirectory: true)
        // Папка с таким же временем уже есть — ничего не перезаписываем.
        guard !fileManager.fileExists(atPath: folder.path) else { return nil }
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            logger.error("Store backup failed: \(String(describing: error), privacy: .public)")
            return nil
        }
        do {
            for suffix in suffixes {
                let source = URL(fileURLWithPath: storeURL.path + suffix)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                try fileManager.copyItem(at: source, to: folder.appendingPathComponent(source.lastPathComponent))
            }
        } catch {
            // Неполная копия не должна считаться резервной.
            try? fileManager.removeItem(at: folder)
            logger.error("Store backup failed: \(String(describing: error), privacy: .public)")
            return nil
        }
        // Удаляются только самые старые КОПИИ сверх лимита; сама база не трогается.
        for old in (existing + [(url: folder, date: now)]).dropLast(keep) {
            try? fileManager.removeItem(at: old.url)
        }
        logger.info("Store backup created: \(folder.lastPathComponent, privacy: .public)")
        return folder
    }

    /// Существующие копии, от старой к новой.
    static func backups(in directory: URL, fileManager: FileManager = .default) throws -> [(url: URL, date: Date)] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url in
                let name = url.lastPathComponent
                guard name.hasPrefix(prefix), let date = parse(String(name.dropFirst(prefix.count))) else { return nil }
                return (url, date)
            }
            .sorted { $0.date < $1.date }
    }

    private static func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter
    }

    private static func stamp(_ date: Date) -> String { formatter().string(from: date) }
    private static func parse(_ text: String) -> Date? { formatter().date(from: text) }
}
