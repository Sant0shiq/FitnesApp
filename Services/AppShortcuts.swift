import AppIntents
import Foundation
import SwiftData

/// Команды для Siri, «Быстрых команд» и кнопки действия: вода, вес, остаток калорий.
/// Запись данных — только после подтверждения пользователя (правило CLAUDE.md про голос).
/// Работают с той же базой, что и приложение (`AppDatabase.shared`), без AI и интернета.
enum ShortcutError: Error, CustomLocalizedStringResourceConvertible {
    case database
    case invalidAmount
    case invalidWeight
    case notSaved

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .database: return "Не удалось открыть данные FitLevel. Откройте приложение."
        case .invalidAmount: return "Объём воды должен быть от 1 до 5000 мл."
        case .invalidWeight: return "Вес должен быть от 30 до 300 кг."
        case .notSaved: return "Не удалось сохранить. Откройте приложение и попробуйте ещё раз."
        }
    }
}

@MainActor
private func shortcutContext() throws -> ModelContext {
    guard case .success(let container) = AppDatabase.shared else { throw ShortcutError.database }
    return container.mainContext
}

/// Тексты ответов отдельно от AppIntents, чтобы их можно было проверить тестом.
enum ShortcutTexts {
    static func water(today: Int, goal: Int) -> String {
        "Записано. Сегодня \(Fmt.int(today)) из \(Fmt.int(goal)) мл воды."
    }

    static func caloriesLeft(eaten: Double, goal: Int) -> String {
        let left = Double(goal) - eaten
        if left >= 0 {
            return "Сегодня съедено \(Fmt.int(eaten)) ккал, осталось \(Fmt.int(left)) из \(Fmt.int(goal))."
        }
        return "Сегодня съедено \(Fmt.int(eaten)) ккал, это на \(Fmt.int(-left)) больше нормы \(Fmt.int(goal))."
    }

    static func weightQuestion(new: Double, existing: Double?) -> String {
        if let existing {
            return "Сегодня уже записано \(Fmt.kg(existing)). Заменить на \(Fmt.kg(new))?"
        }
        return "Записать вес \(Fmt.kg(new))?"
    }
}

struct AddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Добавить воду"
    static let description: IntentDescription? = IntentDescription("Записывает выпитую воду в дневник FitLevel за сегодня.")

    @Parameter(title: "Объём, мл", default: 250, inclusiveRange: (1, 5000))
    var milliliters: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Добавить \(\.$milliliters) мл воды")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard WaterService.amountRange.contains(milliliters) else { throw ShortcutError.invalidAmount }
        try await requestConfirmation(result: .result(dialog: "Добавить \(milliliters) мл воды?"))
        let context = try shortcutContext()
        guard WaterService.add(milliliters, to: .now, in: context) else { throw ShortcutError.notSaved }
        let start = DayRange.start(of: .now)
        let end = DayRange.nextDayStart(after: .now)
        let today = try context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
        let goals = Goals(settings: try context.fetch(FetchDescriptor<UserSettings>()).first)
        return .result(dialog: "\(ShortcutTexts.water(today: WaterService.total(today), goal: goals.waterMl))")
    }
}

struct LogWeightIntent: AppIntent {
    static let title: LocalizedStringResource = "Записать вес"
    static let description: IntentDescription? = IntentDescription("Записывает вес за сегодня. Если вес за сегодня уже есть, спросит, заменить ли его.")

    @Parameter(title: "Вес, кг", inclusiveRange: (30, 300))
    var kilograms: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Записать вес \(\.$kilograms) кг")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = try shortcutContext()
        let editor = WeightEditorViewModel(entry: nil, lastWeight: nil)
        editor.weightText = Fmt.number(kilograms)
        guard let weight = editor.parsedWeight else { throw ShortcutError.invalidWeight }
        let existing = try editor.sameDayEntry(in: context)
        let question = ShortcutTexts.weightQuestion(new: weight, existing: existing?.weight)
        try await requestConfirmation(result: .result(dialog: "\(question)"))
        guard editor.save(in: context, replacing: existing) else { throw ShortcutError.notSaved }
        return .result(dialog: "Вес \(Fmt.kg(weight)) записан.")
    }
}

struct CaloriesLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Сколько калорий осталось"
    static let description: IntentDescription? = IntentDescription("Говорит, сколько калорий съедено сегодня и сколько осталось до нормы. Ничего не записывает.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = try shortcutContext()
        let start = DayRange.start(of: .now)
        let end = DayRange.nextDayStart(after: .now)
        let meals = try context.fetch(FetchDescriptor<MealEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
        let goals = Goals(settings: try context.fetch(FetchDescriptor<UserSettings>()).first)
        let eaten = meals.reduce(0) { $0 + $1.kcal }
        return .result(dialog: "\(ShortcutTexts.caloriesLeft(eaten: eaten, goal: goals.calories))")
    }
}

/// Открывает голосового помощника на главной: «Голосовой помощник в FitLevel».
/// Сам ничего не записывает: запись — на экране помощника после подтверждения.
struct OpenVoiceAssistantIntent: AppIntent {
    static let title: LocalizedStringResource = "Голосовой помощник"
    static let description: IntentDescription? = IntentDescription("Открывает FitLevel с микрофоном: еда, вода, вес и подходы одной фразой.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        VoiceAssistantLauncher.requestOpen()
        return .result()
    }
}

/// Флаг «открыть помощника», который видят RootTabView и главная.
enum VoiceAssistantLauncher {
    static let pendingKey = "voiceAssistant.pending"

    static func requestOpen(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: pendingKey)
    }
}

/// Фразы для Siri. Название приложения обязательно в каждой фразе (требование Apple).
struct FormaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddWaterIntent(),
            phrases: [
                "Добавь воду в \(.applicationName)",
                "Запиши воду в \(.applicationName)",
                "\(.applicationName) вода"
            ],
            shortTitle: "Добавить воду",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: LogWeightIntent(),
            phrases: [
                "Запиши вес в \(.applicationName)",
                "\(.applicationName) вес"
            ],
            shortTitle: "Записать вес",
            systemImageName: "scalemass.fill"
        )
        AppShortcut(
            intent: OpenVoiceAssistantIntent(),
            phrases: [
                "Голосовой помощник в \(.applicationName)",
                "Запиши голосом в \(.applicationName)",
                "\(.applicationName) помощник"
            ],
            shortTitle: "Голосовой помощник",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: CaloriesLeftIntent(),
            phrases: [
                "Сколько калорий осталось в \(.applicationName)",
                "\(.applicationName) калории"
            ],
            shortTitle: "Остаток калорий",
            systemImageName: "flame.fill"
        )
    }
}
