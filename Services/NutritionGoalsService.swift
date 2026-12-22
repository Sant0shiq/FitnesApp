import Foundation
import SwiftData

/// Дневные цели питания, которые вводит пользователь.
struct NutritionGoals: Equatable {
    var calories: Int
    var protein: Int
    var fat: Int
    var carbs: Int

    /// Калории, которые дают указанные БЖУ: 4 ккал на грамм белка и углеводов, 9 — на грамм жира.
    var caloriesFromMacros: Int {
        protein * 4 + fat * 9 + carbs * 4
    }

    /// Насколько цель по калориям больше (+) или меньше (−) суммы БЖУ.
    var calorieGap: Int {
        calories - caloriesFromMacros
    }
}

/// Цели питания: допустимые границы и сохранение в настройках.
/// Схема данных не меняется — поля уже есть в `UserSettings`.
/// Цели — личный ориентир пользователя, а не медицинская рекомендация.
enum NutritionGoalsService {
    static let calorieRange = 1000...6000
    static let proteinRange = 0...400
    static let fatRange = 0...300
    static let carbsRange = 0...800

    static let calorieStep = 50
    static let macroStep = 5

    /// Расхождение калорий и БЖУ, начиная с которого показывается подсказка.
    static let noticeableGap = 100

    /// Стартовые цели приложения.
    static var defaults: NutritionGoals {
        let goals = Goals()
        return NutritionGoals(calories: goals.calories, protein: goals.protein, fat: goals.fat, carbs: goals.carbs)
    }

    /// Текущие цели из настроек (или стартовые, если настроек ещё нет).
    static func current(from settings: UserSettings?) -> NutritionGoals {
        let goals = Goals(settings: settings)
        return NutritionGoals(calories: goals.calories, protein: goals.protein, fat: goals.fat, carbs: goals.carbs)
    }

    /// Приводит значения к допустимым границам.
    static func clamped(_ goals: NutritionGoals) -> NutritionGoals {
        NutritionGoals(
            calories: clamp(goals.calories, calorieRange),
            protein: clamp(goals.protein, proteinRange),
            fat: clamp(goals.fat, fatRange),
            carbs: clamp(goals.carbs, carbsRange)
        )
    }

    /// Цель по калориям, равная сумме БЖУ (в допустимых границах, округление до шага).
    static func matchingCalories(for goals: NutritionGoals) -> Int {
        let rounded = Int((Double(goals.caloriesFromMacros) / Double(calorieStep)).rounded()) * calorieStep
        return clamp(rounded, calorieRange)
    }

    /// Подсказка, если калории заметно расходятся с БЖУ. nil — расхождения нет.
    static func gapNote(for goals: NutritionGoals) -> String? {
        let gap = goals.calorieGap
        guard abs(gap) >= noticeableGap else { return nil }
        let direction = gap > 0 ? "больше" : "меньше"
        return "Цель по калориям на \(abs(gap)) ккал \(direction), чем дают указанные БЖУ (\(goals.caloriesFromMacros) ккал)."
    }

    /// Сохраняет цели. Меняются только настройки: записи дневника остаются как были.
    @discardableResult
    static func save(_ goals: NutritionGoals, in context: ModelContext) -> Bool {
        let value = clamped(goals)
        let settings = SettingsService.ensureSettings(in: context)
        return DataStore.perform(context, action: "set nutrition goals", failure: "Цели питания не сохранены.") {
            settings.calorieGoal = value.calories
            settings.proteinGoal = value.protein
            settings.fatGoal = value.fat
            settings.carbsGoal = value.carbs
        }
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
