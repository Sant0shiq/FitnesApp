import Foundation
import SwiftData

/// Как человек ел последние дни относительно поддержания.
enum FuelState: Equatable {
    /// `lowFuel` — сильный дефицит: сегодня лучше разгрузка.
    case surplus, maintenance, deficit, lowFuel, unknown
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
        case .lowFuel:
            return "Питание за \(loggedDays) дн.: сильный дефицит \(amount). Сегодня разгрузка: веса примерно на 10% легче, на подход меньше, без отказа."
        case .maintenance:
            return "Питание за \(loggedDays) дн.: около поддержания. Прибавляй вес по обычному правилу."
        case .unknown:
            return nil
        }
    }

    /// Что делать с нагрузкой — короткая метка для сводки AI-тренера.
    var loadAdvice: String {
        switch state {
        case .surplus: return "можно прибавлять нагрузку (вес или повторения)"
        case .maintenance: return "обычная нагрузка, прибавлять по обычному правилу"
        case .deficit: return "держать рабочие веса, без рекордов"
        case .lowFuel: return "разгрузка: веса примерно на 10% легче, на подход меньше, без отказа"
        case .unknown: return "мало записей еды, вывода нет"
        }
    }

    /// Строка для сводки AI-тренера. nil — анкеты нет и цели тоже (сравнивать не с чем).
    var coachLine: String? {
        guard baselineKcal > 0 else { return nil }
        let base = fromQuestionnaire ? "поддержание по анкете" : "цель калорий"
        guard state != .unknown else {
            return "Нагрузка по питанию: за \(TrainingFuel.windowDays) прошедших дня еда записана в \(loggedDays) дн. — мало, чтобы советовать нагрузку по калориям (\(base) \(baselineKcal) ккал)."
        }
        let diff = difference
        let sign = diff >= 0 ? "+" : "−"
        return "Нагрузка по питанию: за \(loggedDays) из \(TrainingFuel.windowDays) прошедших дней в среднем \(averageKcal) ккал при \(base) \(baselineKcal) ккал (\(sign)\(abs(diff)) в день). Совет приложения на тренировку: \(loadAdvice). На вопросы о нагрузке, весах и тренировке сегодня отвечай с учётом этого; если человек плохо себя чувствует — разгрузка или отдых."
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
    /// Сильный дефицит (разгрузка): от −20% к поддержанию, но не меньше −500 ккал.
    static let lowFuelShare = 0.20
    static let lowFuelMinKcal = 500.0
    /// Насколько облегчать вес в разгрузку.
    static let deloadShare = 0.10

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
        } else if -diff >= max(baseline * lowFuelShare, lowFuelMinKcal) {
            state = .lowFuel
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
