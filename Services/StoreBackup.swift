import Foundation
import OSLog

/// Резервные копии базы на самом iPhone.
///
/// Копия делается при запуске, ДО открытия базы (файлы в этот момент не используются),
/// не чаще раза в `minimumInterval`. В копию входят файл SQLite, его служебные файлы `-wal`, `-shm`
/// и папка `.<имя>_SUPPORT`, где SwiftData хранит большие данные (`.externalStorage`, например фото).
///
/// Копия сначала пишется во временную папку `tmp-…` и только потом переименовывается в `backup-…`,
/// поэтому прерванное копирование никогда не считается готовой копией.
///
/// Копия, после которой база успешно открылась, помечается проверенной. Проверенные копии удаляются
/// только более новыми проверенными: если база перестала открываться, хорошие копии не вытесняются.
/// Хранятся `keep` проверенных и `keep` непроверенных копий; сама база при этом не трогается.
enum StoreBackup {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "backup")
    static let minimumInterval: TimeInterval = 24 * 60 * 60
    static let keep = 3
    private static let prefix = "backup-"
    private static let temporaryPrefix = "tmp-"
    private static let replacedPrefix = "replaced-"
    private static let verifiedMarker = ".verified"
    private static let restoreRequestFile = "restore-request"

    struct Backup {
        let url: URL
        let date: Date
        let isVerified: Bool
    }

    enum RestoreError: Error {
        /// В папке копии нет файла базы.
        case incompleteBackup(URL)
    }

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Backups", isDirectory: true)
    }

    /// Всё, что относится к базе: сам файл, `-wal`, `-shm` и папка внешних данных SwiftData.
    static func storeItems(for storeURL: URL) -> [URL] {
        let directory = storeURL.deletingLastPathComponent()
        let support = "." + storeURL.deletingPathExtension().lastPathComponent + "_SUPPORT"
        return [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm"),
            directory.appendingPathComponent(support, isDirectory: true)
        ]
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
        removeTemporaryFolders(in: backupsDirectory, fileManager: fileManager)
        let existing: [Backup]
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
        let temporary = backupsDirectory.appendingPathComponent(
            temporaryPrefix + stamp(now) + "-" + UUID().uuidString, isDirectory: true)
        do {
            try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
            try copyStoreItems(of: storeURL, into: temporary, fileManager: fileManager)
            try fileManager.moveItem(at: temporary, to: folder)
        } catch {
            // Неполная копия не должна считаться резервной.
            try? fileManager.removeItem(at: temporary)
            logger.error("Store backup failed: \(String(describing: error), privacy: .public)")
            return nil
        }
        prune(in: backupsDirectory, fileManager: fileManager)
        logger.info("Store backup created: \(folder.lastPathComponent, privacy: .public)")
        return folder
    }

    /// Вызывается после успешного открытия базы: копия этого запуска помечается проверенной,
    /// затем удаляются лишние старые копии.
    static func storeOpened(backup: URL?, backupsDirectory: URL = defaultDirectory, fileManager: FileManager = .default) {
        if let backup {
            let marker = backup.appendingPathComponent(verifiedMarker)
            if !fileManager.createFile(atPath: marker.path, contents: Data()) {
                logger.error("Backup not marked verified: \(backup.lastPathComponent, privacy: .public)")
            }
        }
        prune(in: backupsDirectory, fileManager: fileManager)
    }

    /// Готовые копии (с файлом базы), от старой к новой.
    static func backups(in directory: URL, fileManager: FileManager = .default) throws -> [Backup] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url -> Backup? in
                let name = url.lastPathComponent
                guard name.hasPrefix(prefix), let date = parse(String(name.dropFirst(prefix.count))) else { return nil }
                guard containsStore(url, fileManager: fileManager) else { return nil }
                let verified = fileManager.fileExists(atPath: url.appendingPathComponent(verifiedMarker).path)
                return Backup(url: url, date: date, isVerified: verified)
            }
            .sorted { $0.date < $1.date }
    }

    /// Прежние базы, отложенные при восстановлении (`replaced-…`), от старой к новой.
    /// Из них можно восстановиться так же, как из копии, — это отменяет восстановление.
    static func replacedStores(in directory: URL, fileManager: FileManager = .default) throws -> [Backup] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url -> Backup? in
                let name = url.lastPathComponent
                guard name.hasPrefix(replacedPrefix),
                      let date = parse(String(name.dropFirst(replacedPrefix.count).prefix(16))),
                      containsStore(url, fileManager: fileManager) else { return nil }
                return Backup(url: url, date: date, isVerified: false)
            }
            .sorted { $0.date < $1.date }
    }

    // MARK: - Восстановление при следующем запуске

    /// Открытую базу подменить нельзя, поэтому восстановление записывается как просьба
    /// и выполняется при следующем запуске до открытия базы (см. `AppDatabase.open`).
    static func requestRestore(from backup: URL, backupsDirectory: URL = defaultDirectory) throws {
        // Сохраняется только имя папки: восстановление всегда идёт из `backupsDirectory`.
        guard isRestorable(name: backup.lastPathComponent) else {
            throw RestoreError.incompleteBackup(backup)
        }
        try Data(backup.lastPathComponent.utf8)
            .write(to: backupsDirectory.appendingPathComponent(restoreRequestFile), options: .atomic)
    }

    /// Папка, из которой попросили восстановиться, или nil.
    static func requestedRestore(in backupsDirectory: URL = defaultDirectory) -> URL? {
        let file = backupsDirectory.appendingPathComponent(restoreRequestFile)
        guard let data = try? Data(contentsOf: file),
              let name = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              isRestorable(name: name) else { return nil }
        return backupsDirectory.appendingPathComponent(name, isDirectory: true)
    }

    /// Убирает просьбу о восстановлении (в том числе испорченную).
    static func cancelRestoreRequest(backupsDirectory: URL = defaultDirectory, fileManager: FileManager = .default) {
        try? fileManager.removeItem(at: backupsDirectory.appendingPathComponent(restoreRequestFile))
    }

    static func hasRestoreRequest(in backupsDirectory: URL = defaultDirectory, fileManager: FileManager = .default) -> Bool {
        fileManager.fileExists(atPath: backupsDirectory.appendingPathComponent(restoreRequestFile).path)
    }

    /// Размер папки копии в байтах.
    static func size(of folder: URL, fileManager: FileManager = .default) -> Int64 {
        guard let files = fileManager.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// Восстанавливает базу из копии. Вызывать только ДО открытия базы.
    ///
    /// Текущая база не удаляется: её файлы переносятся в `replaced-…` рядом с копиями.
    /// После восстановления `validate` открывает базу; если это не удалось, текущая база
    /// возвращается на место и ошибка пробрасывается (если вернуть не вышло, она остаётся в `replaced-…`).
    /// Возвращает папку с прежней базой.
    @discardableResult
    static func restore(
        from backup: URL,
        to storeURL: URL,
        now: Date = .now,
        fileManager: FileManager = .default,
        validate: (URL) throws -> Void
    ) throws -> URL {
        guard containsStore(backup, fileManager: fileManager) else {
            throw RestoreError.incompleteBackup(backup)
        }
        let replaced = backup.deletingLastPathComponent().appendingPathComponent(
            replacedPrefix + stamp(now) + "-" + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: replaced, withIntermediateDirectories: true)
        let items = storeItems(for: storeURL)
        var moved: [URL] = []
        var copied: [URL] = []
        do {
            for item in items where fileManager.fileExists(atPath: item.path) {
                try fileManager.moveItem(at: item, to: replaced.appendingPathComponent(item.lastPathComponent))
                moved.append(item)
            }
            for item in items {
                let source = backup.appendingPathComponent(item.lastPathComponent)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                // Запоминаем до копирования: прерванная копия тоже должна быть убрана.
                copied.append(item)
                try fileManager.copyItem(at: source, to: item)
            }
            try validate(storeURL)
        } catch {
            // Убираем только то, что пришло из копии: ещё не перенесённые файлы прежней базы не трогаем.
            for item in copied {
                try? fileManager.removeItem(at: item)
            }
            var returnedAll = true
            for item in moved {
                do {
                    try fileManager.moveItem(at: replaced.appendingPathComponent(item.lastPathComponent), to: item)
                } catch {
                    returnedAll = false
                }
            }
            if returnedAll {
                try? fileManager.removeItem(at: replaced)
            } else {
                // Прежняя база осталась в replaced-…: папку не удаляем, иначе данные пропадут.
                logger.fault("Store not returned after failed restore, kept in \(replaced.lastPathComponent, privacy: .public)")
            }
            logger.error("Store restore failed: \(String(describing: error), privacy: .public)")
            throw error
        }
        logger.info("Store restored from \(backup.lastPathComponent, privacy: .public)")
        return replaced
    }

    // MARK: - Внутреннее

    /// Только имя папки копии или отложенной базы, без путей.
    private static func isRestorable(name: String) -> Bool {
        !name.contains("/") && name != ".." && (name.hasPrefix(prefix) || name.hasPrefix(replacedPrefix))
    }

    private static func copyStoreItems(of storeURL: URL, into folder: URL, fileManager: FileManager) throws {
        for item in storeItems(for: storeURL) where fileManager.fileExists(atPath: item.path) {
            try fileManager.copyItem(at: item, to: folder.appendingPathComponent(item.lastPathComponent))
        }
    }

    private static func containsStore(_ folder: URL, fileManager: FileManager) -> Bool {
        let names = (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.contains { name in
            !name.hasPrefix(".") && !name.hasSuffix("-wal") && !name.hasSuffix("-shm")
        }
    }

    /// Удаляет лишние копии: проверенные — только сверх `keep` проверенных, непроверенные — сверх `keep` непроверенных.
    private static func prune(in directory: URL, fileManager: FileManager) {
        guard let all = try? backups(in: directory, fileManager: fileManager) else { return }
        for verified in [true, false] {
            for old in all.filter({ $0.isVerified == verified }).dropLast(keep) {
                try? fileManager.removeItem(at: old.url)
            }
        }
    }

    /// Остатки прерванного копирования.
    private static func removeTemporaryFolders(in directory: URL, fileManager: FileManager) {
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(temporaryPrefix) {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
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
