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
/// Проверенной копия помечается только после проверки самой копии (`AppDatabase.validateBackup`:
/// SQLite-целостность, схема, открытие и чтение всех записей на её временном дубликате).
/// Проверенные копии удаляются только более новыми проверенными: если база перестала открываться,
/// хорошие копии не вытесняются. Хранятся `keep` проверенных и `keep` непроверенных копий.
///
/// Восстановление ведёт журнал `restore-journal`: если приложение прервётся посередине,
/// при следующем запуске прежняя база возвращается на место (`recoverInterruptedRestore`).
enum StoreBackup {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "backup")
    static let minimumInterval: TimeInterval = 24 * 60 * 60
    static let keep = 3
    private static let prefix = "backup-"
    private static let temporaryPrefix = "tmp-"
    private static let replacedPrefix = "replaced-"
    /// Копии, загруженные из файла `.formabackup` («Файлы»).
    /// Имя: `imported-<дата создания копии>-<отпечаток содержимого>`, см. `importedFolder`.
    /// Автоматически не удаляются: их сделал и выбрал сам пользователь.
    static let importedPrefix = "imported-"
    /// Отметка «Проверена». Прежняя отметка `.verified` ставилась после открытия рабочей базы,
    /// а не копии, поэтому не учитывается: такие копии считаются непроверенными.
    private static let verifiedMarker = ".checked"
    private static let restoreRequestFile = "restore-request"
    private static let restoreJournalFile = "restore-journal"
    /// Имя файла базы SwiftData по умолчанию (`ModelConfiguration` без явного URL).
    static let defaultStoreName = "default.store"

    struct Backup {
        let url: URL
        let date: Date
        let isVerified: Bool
    }

    enum RestoreError: Error {
        /// В папке копии нет файла базы.
        case incompleteBackup(URL)
        /// Не завершено прошлое восстановление (есть журнал) — новое не начинается.
        case restoreInProgress
        /// Просьбу о восстановлении не удалось удалить: восстановление не выполняется,
        /// иначе оно повторилось бы при следующем запуске и стёрло новые записи.
        case requestNotRemoved
        /// Прежнюю базу не удалось вернуть после прерванного восстановления; она лежит в этой папке.
        case rollbackIncomplete(URL)
    }

    /// Итог проверки журнала при запуске.
    enum RecoveryOutcome: Equatable {
        /// Восстановление успело завершиться, убран только журнал.
        case completed
        /// Восстановление прервалось, прежняя база возвращена на место.
        case rolledBack
    }

    /// Журнал восстановления: пишется до первого изменения файлов базы.
    private struct RestoreJournal: Codable {
        /// Папка копии, из которой восстанавливали.
        var source: String
        /// Папка, куда отложена прежняя база.
        var replaced: String
        /// Какие файлы базы были на месте до начала: только их можно возвращать из `replaced`.
        var original: [String]
        /// true — восстановленная база проверена, откатывать нельзя.
        var committed: Bool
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
        force: Bool = false,
        fileManager: FileManager = .default
    ) -> URL? {
        guard fileManager.fileExists(atPath: storeURL.path) else { return nil }   // первый запуск
        removeTemporaryFolders(in: backupsDirectory, fileManager: fileManager)
        let existing: [Backup]
        do {
            existing = try backups(in: backupsDirectory, storeName: storeURL.lastPathComponent, fileManager: fileManager)
        } catch {
            logger.error("Store backup skipped: \(String(describing: error), privacy: .public)")
            return nil
        }
        // Если часы перевели назад (возраст < 0), копию всё равно делаем.
        // force — копия перед миграцией схемы: делается, даже если сегодня копия уже была.
        if !force, let latest = existing.last {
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

    /// Копия ОТКРЫТОЙ базы (перед очисткой данных): согласованный снимок SQLite (`VACUUM INTO`)
    /// вместе с фото, как при выгрузке в «Файлы». Копия проверяется целиком и помечается «Проверена»;
    /// если проверка не прошла, копия удаляется и бросается ошибка. Появляется в списке
    /// «Резервные копии», из неё можно восстановиться.
    @discardableResult
    static func backupOpenStore(
        storeURL: URL,
        backupsDirectory: URL = defaultDirectory,
        now: Date = .now,
        fileManager: FileManager = .default
    ) throws -> URL {
        let storeName = storeURL.lastPathComponent
        try fileManager.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        removeTemporaryFolders(in: backupsDirectory, fileManager: fileManager)
        // Время в имени — до секунды; если такая папка уже есть, берём следующую секунду.
        var date = now
        while fileManager.fileExists(atPath: backupsDirectory.appendingPathComponent(prefix + stamp(date)).path) {
            date = date.addingTimeInterval(1)
        }
        let folder = backupsDirectory.appendingPathComponent(prefix + stamp(date), isDirectory: true)
        let temporary = backupsDirectory.appendingPathComponent(
            temporaryPrefix + stamp(date) + "-" + UUID().uuidString, isDirectory: true)
        do {
            try BackupExport.makeConsistentSnapshot(of: storeURL, in: temporary, fileManager: fileManager)
            try AppDatabase.validateBackup(temporary, storeName: storeName)
            try fileManager.moveItem(at: temporary, to: folder)
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
        guard markVerified(folder, fileManager: fileManager) else {
            try? fileManager.removeItem(at: folder)
            throw CocoaError(.fileWriteUnknown)
        }
        prune(in: backupsDirectory, fileManager: fileManager)
        logger.info("Open store backup created: \(folder.lastPathComponent, privacy: .public)")
        return folder
    }

    /// Помечает копию проверенной. Вызывать только после успешной проверки самой копии.
    @discardableResult
    static func markVerified(_ backup: URL, fileManager: FileManager = .default) -> Bool {
        let marker = backup.appendingPathComponent(verifiedMarker)
        guard fileManager.createFile(atPath: marker.path, contents: Data()) else {
            logger.error("Backup not marked verified: \(backup.lastPathComponent, privacy: .public)")
            return false
        }
        return true
    }

    /// Удаляет лишние старые копии (см. `keep`).
    static func pruneOldBackups(in directory: URL = defaultDirectory, fileManager: FileManager = .default) {
        prune(in: directory, fileManager: fileManager)
    }

    /// Готовые копии (с непустым файлом базы `storeName`), от старой к новой.
    /// Это только проверка состава; перед восстановлением копия проверяется полностью.
    static func backups(
        in directory: URL, storeName: String = defaultStoreName, fileManager: FileManager = .default
    ) throws -> [Backup] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url -> Backup? in
                let name = url.lastPathComponent
                guard name.hasPrefix(prefix), let date = parse(String(name.dropFirst(prefix.count))) else { return nil }
                guard containsStore(url, storeName: storeName, fileManager: fileManager) else { return nil }
                let verified = fileManager.fileExists(atPath: url.appendingPathComponent(verifiedMarker).path)
                return Backup(url: url, date: date, isVerified: verified)
            }
            .sorted { $0.date < $1.date }
    }

    /// Прежние базы, отложенные при восстановлении (`replaced-…`), от старой к новой.
    /// Из них можно восстановиться так же, как из копии, — это отменяет восстановление.
    static func replacedStores(
        in directory: URL, storeName: String = defaultStoreName, fileManager: FileManager = .default
    ) throws -> [Backup] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url -> Backup? in
                let name = url.lastPathComponent
                guard name.hasPrefix(replacedPrefix),
                      let date = parse(String(name.dropFirst(replacedPrefix.count).prefix(16))),
                      containsStore(url, storeName: storeName, fileManager: fileManager) else { return nil }
                return Backup(url: url, date: date, isVerified: false)
            }
            .sorted { $0.date < $1.date }
    }

    /// Копии, загруженные из файла (`imported-…`), от старой к новой. Дата — когда копия была сделана.
    static func importedBackups(
        in directory: URL, storeName: String = defaultStoreName, fileManager: FileManager = .default
    ) throws -> [Backup] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url -> Backup? in
                let name = url.lastPathComponent
                guard name.hasPrefix(importedPrefix),
                      let date = parse(String(name.dropFirst(importedPrefix.count).prefix(16))),
                      containsStore(url, storeName: storeName, fileManager: fileManager) else { return nil }
                let verified = fileManager.fileExists(atPath: url.appendingPathComponent(verifiedMarker).path)
                return Backup(url: url, date: date, isVerified: verified)
            }
            .sorted { $0.date < $1.date }
    }

    /// Папка для копии из файла: дата создания (для списка) и отпечаток содержимого (для различения).
    /// Две разные копии с одинаковой датой получают разные папки; один и тот же файл — одну.
    static func importedFolder(createdAt: Date, contentID: String, in directory: URL = defaultDirectory) -> URL {
        let id = String(contentID.lowercased().filter { "0123456789abcdef".contains($0) }.prefix(32))
        return directory.appendingPathComponent(importedPrefix + stamp(createdAt) + "-" + id, isDirectory: true)
    }

    static func isVerified(_ backup: URL, fileManager: FileManager = .default) -> Bool {
        fileManager.fileExists(atPath: backup.appendingPathComponent(verifiedMarker).path)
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

    /// Убирает просьбу о восстановлении (в том числе испорченную). Ошибка не скрывается:
    /// если файл остался, вызывающий не должен выполнять восстановление.
    static func removeRestoreRequest(backupsDirectory: URL = defaultDirectory, fileManager: FileManager = .default) throws {
        let file = backupsDirectory.appendingPathComponent(restoreRequestFile)
        guard fileManager.fileExists(atPath: file.path) else { return }
        try fileManager.removeItem(at: file)
        guard !fileManager.fileExists(atPath: file.path) else { throw RestoreError.requestNotRemoved }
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
    /// До первого изменения пишется журнал; если приложение прервётся, при следующем запуске
    /// `recoverInterruptedRestore` вернёт прежнюю базу. После копирования `validate` открывает
    /// восстановленную базу; при ошибке прежняя база возвращается на место и ошибка пробрасывается
    /// (если вернуть не вышло, она остаётся в `replaced-…`, а журнал — для повтора при запуске).
    /// Возвращает папку с прежней базой.
    @discardableResult
    static func restore(
        from backup: URL,
        to storeURL: URL,
        now: Date = .now,
        fileManager: FileManager = .default,
        validate: (URL) throws -> Void
    ) throws -> URL {
        guard containsStore(backup, storeName: storeURL.lastPathComponent, fileManager: fileManager) else {
            throw RestoreError.incompleteBackup(backup)
        }
        let directory = backup.deletingLastPathComponent()
        let journalURL = directory.appendingPathComponent(restoreJournalFile)
        guard !fileManager.fileExists(atPath: journalURL.path) else { throw RestoreError.restoreInProgress }

        let replaced = directory.appendingPathComponent(
            replacedPrefix + stamp(now) + "-" + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: replaced, withIntermediateDirectories: true)
        let items = storeItems(for: storeURL)
        var journal = RestoreJournal(
            source: backup.lastPathComponent,
            replaced: replaced.lastPathComponent,
            original: items.filter { fileManager.fileExists(atPath: $0.path) }.map(\.lastPathComponent),
            committed: false)
        do {
            try write(journal, to: journalURL)
        } catch {
            try? fileManager.removeItem(at: replaced)   // пустая папка: база ещё не тронута
            throw error
        }

        do {
            for item in items where journal.original.contains(item.lastPathComponent) {
                try fileManager.moveItem(at: item, to: replaced.appendingPathComponent(item.lastPathComponent))
            }
            for item in items {
                let source = backup.appendingPathComponent(item.lastPathComponent)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                try fileManager.copyItem(at: source, to: item)
            }
            try validate(storeURL)
            journal.committed = true
            try write(journal, to: journalURL)
        } catch {
            if rollBack(journal, storeURL: storeURL, directory: directory, fileManager: fileManager) {
                try? fileManager.removeItem(at: journalURL)
                removeIfEmpty(replaced, fileManager: fileManager)
            } else {
                // Прежняя база осталась в replaced-…, журнал оставлен: откат повторится при запуске.
                logger.fault("Store not returned after failed restore, kept in \(replaced.lastPathComponent, privacy: .public)")
            }
            logger.error("Store restore failed: \(String(describing: error), privacy: .public)")
            throw error
        }
        // Восстановление завершено. Если журнал не удалится, при запуске он будет убран (committed).
        try? fileManager.removeItem(at: journalURL)
        logger.info("Store restored from \(backup.lastPathComponent, privacy: .public)")
        return replaced
    }

    /// Вызывать при запуске до открытия базы. Если прошлое восстановление прервалось,
    /// возвращает прежнюю базу на место. nil — журнала нет.
    /// Бросает ошибку, если вернуть базу не удалось: открывать базу в этом случае нельзя,
    /// иначе SwiftData создаст на её месте пустую.
    static func recoverInterruptedRestore(
        storeURL: URL, backupsDirectory: URL = defaultDirectory, fileManager: FileManager = .default
    ) throws -> RecoveryOutcome? {
        let journalURL = backupsDirectory.appendingPathComponent(restoreJournalFile)
        guard fileManager.fileExists(atPath: journalURL.path) else { return nil }
        let journal = try JSONDecoder().decode(RestoreJournal.self, from: Data(contentsOf: journalURL))
        if journal.committed {
            try fileManager.removeItem(at: journalURL)
            return .completed
        }
        let replaced = backupsDirectory.appendingPathComponent(journal.replaced, isDirectory: true)
        guard rollBack(journal, storeURL: storeURL, directory: backupsDirectory, fileManager: fileManager) else {
            throw RestoreError.rollbackIncomplete(replaced)
        }
        try fileManager.removeItem(at: journalURL)
        removeIfEmpty(replaced, fileManager: fileManager)
        logger.info("Interrupted restore rolled back")
        return .rolledBack
    }

    // MARK: - Внутреннее

    /// Только имя папки копии или отложенной базы, без путей.
    private static func isRestorable(name: String) -> Bool {
        !name.contains("/") && name != ".." && (name.hasPrefix(prefix) || name.hasPrefix(replacedPrefix) || name.hasPrefix(importedPrefix))
    }

    private static func copyStoreItems(of storeURL: URL, into folder: URL, fileManager: FileManager) throws {
        for item in storeItems(for: storeURL) where fileManager.fileExists(atPath: item.path) {
            try fileManager.copyItem(at: item, to: folder.appendingPathComponent(item.lastPathComponent))
        }
    }

    /// В папке есть непустой файл базы с точным именем `storeName` (посторонние файлы не в счёт).
    private static func containsStore(_ folder: URL, storeName: String, fileManager: FileManager) -> Bool {
        var isDirectory: ObjCBool = false
        let file = folder.appendingPathComponent(storeName)
        guard fileManager.fileExists(atPath: file.path, isDirectory: &isDirectory), !isDirectory.boolValue,
              let size = (try? fileManager.attributesOfItem(atPath: file.path))?[.size] as? NSNumber else { return false }
        return size.int64Value > 0
    }

    /// Возвращает на место файлы прежней базы по журналу. Идемпотентно: можно повторять после сбоя.
    /// Возвращаются только файлы, бывшие на месте до начала; всё прочее на их путях пришло из копии.
    private static func rollBack(
        _ journal: RestoreJournal, storeURL: URL, directory: URL, fileManager: FileManager
    ) -> Bool {
        let replaced = directory.appendingPathComponent(journal.replaced, isDirectory: true)
        var returnedAll = true
        for item in storeItems(for: storeURL) {
            let name = item.lastPathComponent
            let saved = replaced.appendingPathComponent(name)
            do {
                if journal.original.contains(name) {
                    // Не перенесён — прежний файл и так на месте.
                    guard fileManager.fileExists(atPath: saved.path) else { continue }
                    if fileManager.fileExists(atPath: item.path) {
                        try fileManager.removeItem(at: item)   // это файл из копии
                    }
                    try fileManager.moveItem(at: saved, to: item)
                } else if fileManager.fileExists(atPath: item.path) {
                    try fileManager.removeItem(at: item)       // пришёл из копии, прежде его не было
                }
            } catch {
                returnedAll = false
            }
        }
        return returnedAll
    }

    private static func write(_ journal: RestoreJournal, to url: URL) throws {
        try JSONEncoder().encode(journal).write(to: url, options: .atomic)
    }

    /// Папку отложенной базы удаляем, только если в ней ничего не осталось.
    private static func removeIfEmpty(_ folder: URL, fileManager: FileManager) {
        guard let contents = try? fileManager.contentsOfDirectory(atPath: folder.path), contents.isEmpty else { return }
        try? fileManager.removeItem(at: folder)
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
