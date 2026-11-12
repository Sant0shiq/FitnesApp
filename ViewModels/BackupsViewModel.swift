import Foundation
import Observation

/// Экран «Резервные копии»: список копий на iPhone и просьба восстановить данные из одной из них.
/// Само восстановление выполняется при следующем запуске, до открытия базы (`AppDatabase.open`).
@Observable
final class BackupsViewModel {
    struct Item: Identifiable, Equatable {
        let url: URL
        let date: Date
        let isVerified: Bool
        let size: Int64
        var id: URL { url }
    }

    /// Копии, от новой к старой.
    private(set) var backups: [Item] = []
    /// Данные, отложенные при прошлых восстановлениях, от новых к старым.
    private(set) var replaced: [Item] = []
    /// Из чего восстановиться при следующем запуске.
    private(set) var requested: URL?
    private(set) var errorMessage: String?

    private let directory: URL

    init(directory: URL = StoreBackup.defaultDirectory) {
        self.directory = directory
    }

    func load() {
        do {
            backups = try StoreBackup.backups(in: directory).reversed().map { item($0) }
            replaced = try StoreBackup.replacedStores(in: directory).reversed().map { item($0) }
            errorMessage = nil
        } catch {
            errorMessage = "Не удалось прочитать список копий."
        }
        requested = StoreBackup.requestedRestore(in: directory)
    }

    /// Дата копии, из которой запланировано восстановление.
    var requestedDate: Date? {
        guard let requested else { return nil }
        return (backups + replaced).first { $0.url.lastPathComponent == requested.lastPathComponent }?.date
    }

    func requestRestore(from item: Item) {
        do {
            try StoreBackup.requestRestore(from: item.url, backupsDirectory: directory)
            requested = StoreBackup.requestedRestore(in: directory)
            errorMessage = nil
        } catch {
            errorMessage = "Не удалось запланировать восстановление."
        }
    }

    func cancelRequest() {
        do {
            try StoreBackup.removeRestoreRequest(backupsDirectory: directory)
            requested = nil
            errorMessage = nil
        } catch {
            // Просьба осталась: при запуске восстановление всё равно не выполнится, пока её не удастся удалить.
            requested = StoreBackup.requestedRestore(in: directory)
            errorMessage = "Не удалось отменить восстановление. Попробуйте ещё раз."
        }
    }

    private func item(_ backup: StoreBackup.Backup) -> Item {
        Item(url: backup.url, date: backup.date, isVerified: backup.isVerified, size: StoreBackup.size(of: backup.url))
    }
}
