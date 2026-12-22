import Foundation

/// Короткий вывод за период для вкладки «Прогресс».
struct ProgressInsight: Identifiable, Equatable {
    enum Kind: Equatable {
        /// Всё идёт как надо.
        case good
        /// Стоит обратить внимание.
        case attention
        /// Просто факт.
        case info
    }

    let kind: Kind
    let text: String
    var id: String { text }
}

/// Данные периода, по которым строятся выводы. Всё уже посчитано по дневнику.
struct ProgressInsightInput {
    var periodDays: Int
    var goal: BodyGoal?
    /// Изменение веса за период, кг (nil — мало взвешиваний).
    var weightChange: Double?
    var nutrition: NutritionPeriodStats
    var goals: Goals
    var workouts: Int
    var previousWorkouts: Int
    /// Средние шаги за дни, когда они есть (nil — нет данных).
    var averageSteps: Int?
}

/// Выводы на простых правилах, без AI. Это ориентиры по записям дневника, а не медицинские рекомендации.
enum ProgressInsights {
    static func make(_ input: ProgressInsightInput) -> [ProgressInsight] {
        var result: [ProgressInsight] = []
        if let weight = weightInsight(input) { result.append(weight) }
        result.append(contentsOf: nutritionInsights(input))
        if let workouts = workoutInsight(input) { result.append(workouts) }
        if let steps = stepsInsight(input) { result.append(steps) }
        return result
    }

    // MARK: - Правила

    private static func weightInsight(_ input: ProgressInsightInput) -> ProgressInsight? {
        guard let change = input.weightChange else { return nil }
        let text = Fmt.signedKg(change)
        let amount = Fmt.kg(abs(change))
        switch input.goal {
        case .lose:
            if change <= -0.1 { return .init(kind: .good, text: "Вес снижается: \(text) за период.") }
            if change >= 0.1 { return .init(kind: .attention, text: "Вес вырос на \(amount), а цель — похудение. Сверь калории с нормой.") }
            return .init(kind: .info, text: "Вес почти не изменился за период. Для похудения нужен небольшой дефицит калорий.")
        case .gain:
            if change >= 0.1 { return .init(kind: .good, text: "Вес растёт: \(text) за период.") }
            if change <= -0.1 { return .init(kind: .attention, text: "Вес снизился на \(amount), а цель — набор. Похоже, калорий не хватает.") }
            return .init(kind: .info, text: "Вес почти не изменился за период. Для набора нужен небольшой профицит калорий.")
        case .maintain:
            if abs(change) <= 0.5 { return .init(kind: .good, text: "Вес стабилен: \(text) за период.") }
            return .init(kind: .info, text: "Вес изменился на \(text) за период.")
        case nil:
            return .init(kind: .info, text: "Вес за период: \(text).")
        }
    }

    private static func nutritionInsights(_ input: ProgressInsightInput) -> [ProgressInsight] {
        let stats = input.nutrition
        guard stats.daysLogged > 0 else { return [] }
        var result: [ProgressInsight] = []

        if Double(stats.daysLogged) < Double(input.periodDays) * 0.5 {
            result.append(.init(
                kind: .info,
                text: "Еда записана в \(ProgressStreak.daysText(stats.daysLogged)) из \(input.periodDays): выводы по питанию приблизительные."
            ))
        }

        let goalKcal = Double(input.goals.calories)
        if goalKcal > 0 {
            let difference = stats.averageKcal - goalKcal
            if abs(difference) <= goalKcal * 0.1 {
                result.append(.init(kind: .good, text: "Калории в среднем близко к цели: \(Fmt.int(stats.averageKcal)) из \(Fmt.int(goalKcal)) ккал."))
            } else if difference > 0 {
                result.append(.init(kind: .attention, text: "Калорий в среднем на \(Fmt.int(difference)) ккал больше цели."))
            } else {
                result.append(.init(kind: .attention, text: "Калорий в среднем на \(Fmt.int(-difference)) ккал меньше цели."))
            }
        }

        let goalProtein = Double(input.goals.protein)
        if goalProtein > 0 {
            if stats.averageProtein < goalProtein * 0.8 {
                result.append(.init(kind: .attention, text: "Белка в среднем \(Fmt.int(stats.averageProtein)) из \(Fmt.int(goalProtein)) г. Добавь белковый продукт в 1–2 приёма пищи."))
            } else if stats.averageProtein >= goalProtein * 0.9 {
                result.append(.init(kind: .good, text: "Белка достаточно: в среднем \(Fmt.int(stats.averageProtein)) г."))
            }
        }
        return result
    }

    private static func workoutInsight(_ input: ProgressInsightInput) -> ProgressInsight? {
        let current = input.workouts
        let previous = input.previousWorkouts
        if current == 0 && previous == 0 { return nil }
        if current == 0 {
            return .init(kind: .attention, text: "За период тренировок нет, а в прошлом было \(previous).")
        }
        if current > previous {
            return .init(kind: .good, text: "Тренировок больше, чем в прошлом периоде: \(current) против \(previous).")
        }
        if current < previous {
            return .init(kind: .attention, text: "Тренировок меньше, чем в прошлом периоде: \(current) против \(previous).")
        }
        return .init(kind: .info, text: "Тренировок столько же, сколько в прошлом периоде: \(current).")
    }

    private static func stepsInsight(_ input: ProgressInsightInput) -> ProgressInsight? {
        guard let steps = input.averageSteps, steps > 0 else { return nil }
        if steps >= input.goals.stepsMin {
            return .init(kind: .good, text: "Шагов в среднем \(Fmt.int(steps)) в день — цель выполнена.")
        }
        return .init(kind: .attention, text: "Шагов в среднем \(Fmt.int(steps)) в день, цель — от \(Fmt.int(input.goals.stepsMin)).")
    }
}
