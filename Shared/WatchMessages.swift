import Foundation

/// Обмен iPhone ↔ Apple Watch через WatchConnectivity. Только Foundation:
/// файл входит и в приложение для iPhone, и в приложение для часов.
/// База остаётся на iPhone; часы присылают команды, iPhone их проверяет и записывает.

/// Сводка дня для часов.
struct WatchSnapshot: Codable, Equatable {
    var kcal: Double
    var kcalGoal: Int
    var waterMl: Int
    var waterGoal: Int
    /// Начатая тренировка; nil — тренировки сейчас нет.
    var workoutTitle: String?
    /// Упражнение, на котором пользователь сейчас.
    var currentExercise: String?
    /// Выполнено подходов в начатой тренировке.
    var completedSets: Int
    var updatedAt: Date

    static let empty = WatchSnapshot(kcal: 0, kcalGoal: 0, waterMl: 0, waterGoal: 0, workoutTitle: nil, currentExercise: nil, completedSets: 0, updatedAt: .distantPast)
}

/// Подход, распознанный на iPhone из фразы с часов. Пользователь подтверждает на часах.
struct WatchSetDraft: Codable, Equatable, Identifiable {
    var id: String { "\(exerciseKey)-\(weight ?? -1)-\(reps)-\(count)-\(phrase)" }
    var exerciseKey: String
    var exerciseName: String
    var weight: Double?
    var reps: Int
    var count: Int
    var phrase: String
}

/// Запрос с часов.
enum WatchRequest: Codable, Equatable {
    case snapshot
    /// Разобрать фразу о подходах (продиктована на часах). Ничего не записывает.
    case parseSets(text: String)
    /// Записать подтверждённые на часах подходы.
    case logSets([WatchSetDraft])
    /// Добавить воду (после подтверждения на часах).
    case addWater(milliliters: Int)
}

/// Ответ iPhone.
struct WatchReply: Codable, Equatable {
    var snapshot: WatchSnapshot
    var drafts: [WatchSetDraft] = []
    /// Что сказать пользователю: «Записано подходов: 2», «Начните тренировку на iPhone».
    var message: String?
    var ok: Bool = true
}

/// Упаковка в словарь WatchConnectivity: одно поле с JSON.
enum WatchWire {
    static let key = "forma"

    static func encode<T: Encodable>(_ value: T) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(value) else { return [:] }
        return [key: data]
    }

    static func decode<T: Decodable>(_ type: T.Type, from dictionary: [String: Any]) -> T? {
        guard let data = dictionary[key] as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
