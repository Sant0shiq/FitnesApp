import Foundation
import SwiftData

/// Как человек ел последние дни относительно поддержания.
enum FuelState: Equatable {
    case surplus, maintenance, deficit, unknown
}

/// Итог по питанию для тренировки: средние калории за последние дни против поддержания.
struct FuelCheck: Equatable {
    let state: FuelState
    /// Среднее за записанные дни, ккал.
    let averageKcal: Int
    /// С чем сравниваем: поддержание по анкете или цель калорий.
    let baselineKcal: Int
    /// Сколько дней с записями еды попало в расчёт.
    let loggedDays: Int
    /// true — поддержание посчитано по анкете, false — взята цель калорий.
    let fromQuestionnaire: Bool

    var difference: Int { averageKcal - baselineKcal }

    /// Строка для экрана тренировки.
    var summary: String? {
        let diff = difference
        let sign = diff >= 0 ? "+" : "−"
        let amount = "\(sign)\(abs(diff)) ккал в день"
        switch state {
        case .surplus:
            return "Питание за \(loggedDays) дн.: профицит \(amount). Сил на восстановление хватает — сегодня можно прибавлять нагрузку."
        case .deficit:
            return "Питание за \(loggedDays) дн.: дефицит \(amount). Держи рабочие веса, рекорды сегодня не обязательны."
        case .maintenance:
            return "Питание за \(loggedDays) дн.: около поддержания. Прибавляй вес по обычному правилу."
        case .unknown:
            return nil
        }
    }
}

/// Связь питания и нагрузки. Только подсказки: веса в подходы не подставляются.
enum TrainingFuel {
    /// Сколько прошедших дней смотрим (сегодня не считается: день ещё не закончен).
    static let windowDays = 3
    /// Минимум дней с записями еды, иначе вывод ненадёжен.
    static let minLoggedDays = 2
    /// Профицит: от +5% к поддержанию, но не меньше +150 ккал.
    static let surplusShare = 0.05
    static let surplusMinKcal = 150.0
    /// Дефицит: от −10% к поддержанию, но не меньше −250 ккал.
    static let deficitShare = 0.10
    static let deficitMinKcal = 250.0

    /// `dailyKcal` — калории по прошедшим дням окна (0 — в этот день ничего не записано).
    static func check(dailyKcal: [Double], baseline: Double, fromQuestionnaire: Bool) -> FuelCheck {
        let logged = dailyKcal.filter { $0 > 0 }
        guard baseline > 0, logged.count >= minLoggedDays else {
            return FuelCheck(state: .unknown, averageKcal: 0, baselineKcal: Int(baseline.rounded()),
                             loggedDays: logged.count, fromQuestionnaire: fromQuestionnaire)
        }
        let average = logged.reduce(0, +) / Double(logged.count)
        let diff = average - baseline
        let state: FuelState
        if diff >= max(baseline * surplusShare, surplusMinKcal) {
            state = .surplus
        } else if -diff >= max(baseline * deficitShare, deficitMinKcal) {
            state = .deficit
        } else {
            state = .maintenance
        }
        return FuelCheck(state: state, averageKcal: Int(average.rounded()), baselineKcal: Int(baseline.rounded()),
                         loggedDays: logged.count, fromQuestionnaire: fromQuestionnaire)
    }

    /// Калории по каждому из `windowDays` дней перед `now`.
    static func dailyKcal(_ meals: [MealEntry], before now: Date, calendar: Calendar = .current) -> [Double] {
        let today = calendar.startOfDay(for: now)
        return (1...windowDays).map { back in
            guard let start = calendar.date(byAdding: .day, value: -back, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { return 0 }
            return meals.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.kcal }
        }
    }

    /// Считает по базе: еда за окно, поддержание по анкете (или цель калорий, если анкеты нет).
    static func current(in context: ModelContext, now: Date = .now, calendar: Calendar = .current) -> FuelCheck {
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -windowDays, to: today) ?? today
        let meals = (try? context.fetch(FetchDescriptor<MealEntry>(
            predicate: #Predicate<MealEntry> { $0.date >= from && $0.date < today }
        ))) ?? []
        let settings = try? context.fetch(FetchDescriptor<UserSettings>()).first
        var weightDescriptor = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        weightDescriptor.fetchLimit = 1
        let weight = (try? context.fetch(weightDescriptor))?.first?.weight

        let days = dailyKcal(meals, before: now, calendar: calendar)
        if let profile = NutritionNormCalculator.savedProfile(settings, weightKg: weight) {
            let maintenance = Double(NutritionNormCalculator.norm(for: profile).maintenance)
            return check(dailyKcal: days, baseline: maintenance, fromQuestionnaire: true)
        }
        let goal = NutritionGoalsService.current(from: settings).calories
        return check(dailyKcal: days, baseline: Double(goal), fromQuestionnaire: false)
    }
}
