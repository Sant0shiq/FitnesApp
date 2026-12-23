import Foundation

/// Предложение поправить норму калорий по динамике веса.
/// Само ничего не меняет: применяется только после подтверждения пользователя.
struct NormSuggestion: Equatable {
    /// Недельное изменение среднего веса (кг), минус — вес снижается.
    let weeklyChange: Double
    /// Средние калории за дни с записями еды.
    let averageIntake: Int
    /// Сколько дней с записями еды учтено.
    let loggedDays: Int
    let current: NutritionGoals
    let suggested: NutritionGoals

    var delta: Int { suggested.calories - current.calories }

    var title: String {
        delta < 0 ? "Можно снизить норму на \(-delta) ккал" : "Можно поднять норму на \(delta) ккал"
    }

    var detail: String {
        let change = Fmt.number(abs(weeklyChange), digits: 2)
        let direction: String
        if abs(weeklyChange) < 0.05 {
            direction = "почти не меняется"
        } else {
            direction = weeklyChange < 0 ? "снижается на \(change) кг/нед" : "растёт на \(change) кг/нед"
        }
        return "За 2 недели средний вес \(direction), а еды в среднем \(averageIntake) ккал в день (\(loggedDays) дн. с записями) при норме \(current.calories). Новая норма — \(suggested.calories) ккал, углеводы \(suggested.carbs) г, белок без изменений. Это ориентир, а не медицинская рекомендация."
    }
}

/// Подсказка по норме КБЖУ: сравнивает темп веса с целью, но только если
/// человек действительно ел около своей нормы. Иначе менять норму бессмысленно.
enum NormAdjustmentAdvisor {
    /// Шаг поправки, ккал.
    static let step = 150
    /// Ниже этого норма не опускается подсказкой.
    static let minimumCalories = 1200
    /// Насколько средние калории могут отличаться от нормы, чтобы считать, что её соблюдали.
    static let adherenceTolerance = 200
    /// Минимум дней с записями еды за последние 14 дней.
    static let minLoggedDays = 10
    /// День с меньшей суммой считается неполным и не учитывается.
    static let minDayKcal = 500.0
    /// Минимум дней со взвешиванием за последние 21 день.
    static let minWeighDays = 8
    /// Сколько дней подсказка не показывается после «Не сейчас» или применения.
    static let snoozeDays = 14

    /// Допустимый недельный темп (кг/нед, плюс — рост) для цели.
    static func targetRange(goal: BodyGoal, paceMin: Double, paceMax: Double) -> ClosedRange<Double> {
        switch goal {
        case .lose: return -paceMax ... -paceMin
        case .maintain: return -0.25 ... 0.25
        case .gain: return 0.1 ... 0.4
        }
    }

    static func suggestion(
        daily: [DailyWeight],
        meals: [(date: Date, kcal: Double)],
        goals: NutritionGoals,
        bodyGoal: BodyGoal?,
        paceMin: Double,
        paceMax: Double,
        now: Date = .now
    ) -> NormSuggestion? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let weighStart = calendar.date(byAdding: .day, value: -21, to: today),
              daily.filter({ $0.day >= weighStart }).count >= minWeighDays,
              let change14 = WeightAnalytics.change(overDays: 14, daily: daily),
              let last = daily.last, last.day >= calendar.date(byAdding: .day, value: -3, to: today) ?? today
        else { return nil }
        let weekly = change14 / 2

        // Полные дни с едой за 14 дней до сегодняшнего (сегодня ещё не закончился).
        guard let mealStart = calendar.date(byAdding: .day, value: -14, to: today) else { return nil }
        var perDay: [Date: Double] = [:]
        for meal in meals where meal.date >= mealStart && meal.date < today {
            perDay[calendar.startOfDay(for: meal.date), default: 0] += meal.kcal
        }
        let full = perDay.values.filter { $0 >= minDayKcal }
        guard full.count >= minLoggedDays else { return nil }
        let average = Int((full.reduce(0, +) / Double(full.count)).rounded())
        guard abs(average - goals.calories) <= adherenceTolerance else { return nil }

        let range = targetRange(goal: bodyGoal ?? .lose, paceMin: paceMin, paceMax: paceMax)
        let delta: Int
        if weekly > range.upperBound {
            delta = -step
        } else if weekly < range.lowerBound {
            delta = step
        } else {
            return nil
        }

        let calories = goals.calories + delta
        guard calories >= minimumCalories, NutritionGoalsService.calorieRange.contains(calories) else { return nil }
        let carbs = max(0, goals.carbs + delta / 4)
        let suggested = NutritionGoalsService.clamped(
            NutritionGoals(calories: calories, protein: goals.protein, fat: goals.fat, carbs: carbs)
        )
        return NormSuggestion(
            weeklyChange: weekly,
            averageIntake: average,
            loggedDays: full.count,
            current: goals,
            suggested: suggested
        )
    }
}
