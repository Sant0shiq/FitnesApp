import Foundation

/// Короткая сводка дня для виджета. Приложение пишет её в общую папку App Group, виджет только читает.
/// База SwiftData остаётся на своём месте: в общую папку попадают лишь эти несколько цифр.
struct WidgetSnapshot: Codable, Equatable {
    /// Начало дня, к которому относятся цифры.
    var day: Date
    var kcal: Double
    var kcalGoal: Int
    var protein: Double
    var proteinGoal: Int
    var fat: Double
    var fatGoal: Int
    var carbs: Double
    var carbsGoal: Int
    var waterMl: Int
    var waterGoal: Int
    var updatedAt: Date

    static let appGroup = "group.com.fitnessapp.personaltracker"
    static let fileName = "widget-snapshot.json"

    /// Сводка на другой день: съеденное обнуляется, цели остаются.
    func forDay(_ start: Date) -> WidgetSnapshot {
        guard start != day else { return self }
        var copy = self
        copy.day = start
        copy.kcal = 0
        copy.protein = 0
        copy.fat = 0
        copy.carbs = 0
        copy.waterMl = 0
        return copy
    }

    var kcalLeft: Double { Double(kcalGoal) - kcal }

    /// Доля от 0 до 1 для колец и полосок.
    static func fraction(_ value: Double, of goal: Int) -> Double {
        guard goal > 0 else { return 0 }
        return min(max(value / Double(goal), 0), 1)
    }

    // MARK: - Файл

    /// Папка App Group. nil — группа недоступна (например, подпись без этой возможности).
    static func containerURL(_ fileManager: FileManager = .default) -> URL? {
        fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static func load(from directory: URL? = containerURL()) -> WidgetSnapshot? {
        guard let url = directory?.appendingPathComponent(fileName),
              let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    /// Возвращает false, если общей папки нет или записать не удалось. Приложение от этого не ломается.
    @discardableResult
    func save(to directory: URL? = WidgetSnapshot.containerURL()) -> Bool {
        guard let url = directory?.appendingPathComponent(Self.fileName) else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
