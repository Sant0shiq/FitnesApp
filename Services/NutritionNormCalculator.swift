import Foundation
import SwiftData

/// Пол для формулы основного обмена.
enum BodySex: String, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var title: String { self == .male ? "Мужской" : "Женский" }
}

/// Уровень повседневной активности и множитель к основному обмену.
enum ActivityLevel: String, CaseIterable, Identifiable {
    case sedentary, light, moderate, high, veryHigh
    var id: String { rawValue }

    var title: String {
        switch self {
        case .sedentary: return "Сидячий образ жизни"
        case .light: return "Лёгкая активность"
        case .moderate: return "Средняя активность"
        case .high: return "Высокая активность"
        case .veryHigh: return "Очень высокая"
        }
    }

    var detail: String {
        switch self {
        case .sedentary: return "Офис, мало ходьбы, без тренировок"
        case .light: return "Прогулки или 1–2 тренировки в неделю"
        case .moderate: return "3–4 тренировки в неделю"
        case .high: return "5–6 тренировок в неделю"
        case .veryHigh: return "Тяжёлый физический труд или 2 тренировки в день"
        }
    }

    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .high: return 1.725
        case .veryHigh: return 1.9
        }
    }
}

/// Цель: от неё зависят калории и белок.
enum BodyGoal: String, CaseIterable, Identifiable {
    case lose, maintain, gain
    var id: String { rawValue }

    var title: String {
        switch self {
        case .lose: return "Похудение"
        case .maintain: return "Поддержание"
        case .gain: return "Набор массы"
        }
    }

    /// Поправка к расходу калорий.
    var calorieAdjustment: Double {
        switch self {
        case .lose: return -0.15
        case .maintain: return 0
        case .gain: return 0.10
        }
    }

    /// Белок, граммов на килограмм веса.
    var proteinPerKg: Double {
        switch self {
        case .lose: return 2.0
        case .maintain: return 1.6
        case .gain: return 1.8
        }
    }
}

/// Ответы анкеты.
struct BodyProfile: Equatable {
    var sex: BodySex
    var age: Int
    var heightCm: Double
    var weightKg: Double
    var activity: ActivityLevel
    var goal: BodyGoal
}

/// Результат расчёта: обмен, расход и предлагаемые цели.
struct NutritionNorm: Equatable {
    /// Основной обмен (Миффлин — Сан Жеор), ккал.
    let bmr: Int
    /// Расход с учётом активности, ккал.
    let maintenance: Int
    let goals: NutritionGoals
}

/// Расчёт нормы КБЖУ по анкете. Ориентир для дневника, а не медицинская рекомендация.
enum NutritionNormCalculator {
    static let ageRange = 14...90
    static let heightRange = 120.0...230.0
    static let weightRange = 35.0...250.0

    /// Ответы в допустимых границах.
    static func isValid(_ p: BodyProfile) -> Bool {
        ageRange.contains(p.age) && heightRange.contains(p.heightCm) && weightRange.contains(p.weightKg)
    }

    /// Основной обмен по формуле Миффлина — Сан Жеора.
    static func bmr(_ p: BodyProfile) -> Double {
        let base = 10 * p.weightKg + 6.25 * p.heightCm - 5 * Double(p.age)
        return base + (p.sex == .male ? 5 : -161)
    }

    static func norm(for p: BodyProfile) -> NutritionNorm {
        let bmr = bmr(p)
        let maintenance = bmr * p.activity.factor
        // При похудении калории не опускаются ниже основного обмена.
        let target = max(maintenance * (1 + p.goal.calorieAdjustment), bmr)
        let calories = roundTo(target, step: NutritionGoalsService.calorieStep)

        // Белок: по цели, но не больше 2,2 г/кг и 250 г.
        let protein = min(p.weightKg * p.goal.proteinPerKg, p.weightKg * 2.2, 250)
        // Жиры: 0,9 г/кг, но не больше 30 % калорий.
        let fat = min(p.weightKg * 0.9, Double(calories) * 0.30 / 9)
        // Углеводы — остаток, не меньше 50 г.
        let carbs = max((Double(calories) - protein * 4 - fat * 9) / 4, 50)

        let step = NutritionGoalsService.macroStep
        let goals = NutritionGoalsService.clamped(NutritionGoals(
            calories: calories,
            protein: roundTo(protein, step: step),
            fat: roundTo(fat, step: step),
            carbs: roundTo(carbs, step: step)
        ))
        return NutritionNorm(bmr: Int(bmr.rounded()), maintenance: Int(maintenance.rounded()), goals: goals)
    }

    /// Ответы, уже сохранённые в настройках (nil — анкета не заполнялась).
    static func savedProfile(_ s: UserSettings?, weightKg: Double?) -> BodyProfile? {
        guard let s, let sex = BodySex(rawValue: s.sexRaw),
              let activity = ActivityLevel(rawValue: s.activityLevelRaw),
              let goal = BodyGoal(rawValue: s.goalRaw) else { return nil }
        return BodyProfile(sex: sex, age: s.age, heightCm: s.heightCm,
                           weightKg: weightKg ?? s.startWeight, activity: activity, goal: goal)
    }

    /// Сохраняет ответы и цели. Записи дневника и история веса не меняются.
    @discardableResult
    static func apply(_ p: BodyProfile, norm: NutritionNorm, in context: ModelContext) -> Bool {
        let settings = SettingsService.ensureSettings(in: context)
        let goals = NutritionGoalsService.clamped(norm.goals)
        return DataStore.perform(context, action: "apply nutrition norm", failure: "Норма не сохранена.") {
            settings.sexRaw = p.sex.rawValue
            settings.activityLevelRaw = p.activity.rawValue
            settings.goalRaw = p.goal.rawValue
            settings.age = p.age
            settings.heightCm = p.heightCm
            settings.calorieGoal = goals.calories
            settings.proteinGoal = goals.protein
            settings.fatGoal = goals.fat
            settings.carbsGoal = goals.carbs
        }
    }

    private static func roundTo(_ value: Double, step: Int) -> Int {
        Int((value / Double(step)).rounded()) * step
    }
}
