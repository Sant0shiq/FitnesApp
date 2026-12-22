import Foundation

/// Временные файлы SQLite для тестов.
///
/// Папки баз НЕ удаляются во время прогона. SwiftData/Core Data закрывает файл базы не в момент,
/// когда тест отпускает контейнер, а позже (объекты освобождаются отложенно, вплоть до конца
/// всего прогона). Если удалить папку раньше, SQLite пишет «vnode unlinked while in use»,
/// а отложенное чтение из удалённой базы роняет процесс тестов уже после прогона:
/// `SwiftData/BackingData.swift: Fatal error … invalidated` (CI, 1 и 9 ноября 2026).
///
/// Поэтому каждый процесс тестов пишет в свою папку `FitnessAppTestStores/<id>`,
/// а папки прошлых процессов удаляются при первом обращении (их базы точно закрыты).
enum TestStores {
    private static let parent = FileManager.default.temporaryDirectory
        .appendingPathComponent("FitnessAppTestStores", isDirectory: true)

    /// Папка этого процесса. Создаётся один раз; при этом удаляются папки прошлых прогонов.
    private static let runDirectory: URL = {
        let fileManager = FileManager.default
        let current = parent.appendingPathComponent(UUID().uuidString, isDirectory: true)
        if let leftovers = try? fileManager.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil) {
            for folder in leftovers {
                try? fileManager.removeItem(at: folder)
            }
        }
        try? fileManager.createDirectory(at: current, withIntermediateDirectories: true)
        return current
    }()

    /// Новая пустая папка для одного теста.
    static func makeDirectory(_ prefix: String) throws -> URL {
        let directory = runDirectory.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Путь к файлу базы `store.sqlite` в новой папке.
    static func makeStoreURL(_ prefix: String) throws -> URL {
        try makeDirectory(prefix).appendingPathComponent("store.sqlite")
    }
}
