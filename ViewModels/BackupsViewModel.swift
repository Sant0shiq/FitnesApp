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
    /// Копии, загруженные из «Файлов», от новых к старым.
    private(set) var imported: [Item] = []
    /// Идёт проверка файла копии из «Файлов».
    private(set) var isImporting = false
    private(set) var importError: String?
    /// Только что загруженная копия: для неё сразу спрашивается подтверждение восстановления.
    var justImported: Item?
    /// Из чего восстановиться при следующем запуске.
    private(set) var requested: URL?
    private(set) var errorMessage: String?
    /// Идёт выгрузка копии в файл.
    private(set) var isExporting = false
    /// Готовый проверенный файл копии: его предлагается сохранить в «Файлы».
    var exportedFile: URL?
    private(set) var exportError: String?

    private let directory: URL

    init(directory: URL = StoreBackup.defaultDirectory) {
        self.directory = directory
    }

    func load() {
        do {
            backups = try StoreBackup.backups(in: directory).reversed().map { item($0) }
            replaced = try StoreBackup.replacedStores(in: directory).reversed().map { item($0) }
            imported = try StoreBackup.importedBackups(in: directory).reversed().map { item($0) }
            errorMessage = nil
        } catch {
            errorMessage = "Не удалось прочитать список копий."
        }
        requested = StoreBackup.requestedRestore(in: directory)
    }

    /// Дата копии, из которой запланировано восстановление.
    var requestedDate: Date? {
        guard let requested else { return nil }
        return (backups + replaced + imported).first { $0.url.lastPathComponent == requested.lastPathComponent }?.date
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

    /// Делает файл копии текущих данных. Тяжёлая работа (снимок, проверка, упаковка) — не на главном потоке.
    @MainActor
    func exportCurrentData(storeURL: URL?) async {
        guard !isExporting else { return }
        guard let storeURL else {
            exportError = "Выгрузка недоступна: данные не сохраняются на этом устройстве."
            return
        }
        isExporting = true
        exportError = nil
        let result = await Task.detached(priority: .userInitiated) {
            Result { try BackupExport.export(storeURL: storeURL) }
        }.value
        isExporting = false
        switch result {
        case .success(let url):
            exportedFile = url
        case .failure(let error):
            BackupExport.logger.error("Export failed: \(String(describing: error), privacy: .public)")
            exportError = "Не удалось сделать файл копии: данные не прошли проверку или не хватило места. Данные в приложении не изменились."
        }
    }

    /// Проверяет выбранный в «Файлах» файл и добавляет копию в список. Данные приложения не меняются:
    /// восстановление — только после подтверждения (`requestRestore`).
    @MainActor
    func importBackup(from file: URL) async {
        guard !isImporting else { return }
        isImporting = true
        importError = nil
        let directory = directory
        let result = await Task.detached(priority: .userInitiated) {
            // Файл из «Файлов» доступен только внутри этого разрешения.
            let scoped = file.startAccessingSecurityScopedResource()
            defer { if scoped { file.stopAccessingSecurityScopedResource() } }
            return Result<BackupImport.Imported, Error> { try BackupImport.importArchive(file, backupsDirectory: directory) }
        }.value
        isImporting = false
        switch result {
        case .success(let imported):
            load()
            justImported = self.imported.first { $0.url.lastPathComponent == imported.folder.lastPathComponent }
        case .failure(let error):
            BackupImport.logger.error("Import failed: \(String(describing: error), privacy: .public)")
            importError = Self.importMessage(for: error)
        }
    }

    static func importMessage(for error: Error) -> String {
        if case .notEnoughSpace(let needed)? = error as? BackupImport.Failure {
            return "Недостаточно места на iPhone: для проверки копии нужно около \(needed.formatted(.byteCount(style: .file)))."
        }
        if case .missingExternalData? = error as? StoreValidator.Failure {
            return "В копии не хватает фото: она неполная и не загружена. Данные в приложении не изменились."
        }
        switch error as? BackupArchive.Failure {
        case .notBackupFile?:
            return "Это не файл резервной копии приложения."
        case .unsupportedFormat?, .unsupportedSchema?:
            return "Копия сделана другой версией приложения и не может быть загружена."
        case .sizeMismatch?, .checksumMismatch?, .invalidManifest?:
            return "Файл копии повреждён или неполный. Данные в приложении не изменились."
        default:
            return "Копия не прошла проверку. Данные в приложении не изменились."
        }
    }

    /// Файл уже сохранён в «Файлы» (или пользователь отказался) — временная копия не нужна.
    func finishExport() {
        if let exportedFile {
            try? FileManager.default.removeItem(at: exportedFile)
        }
        exportedFile = nil
    }

    private func item(_ backup: StoreBackup.Backup) -> Item {
        Item(url: backup.url, date: backup.date, isVerified: backup.isVerified, size: StoreBackup.size(of: backup.url))
    }
}
