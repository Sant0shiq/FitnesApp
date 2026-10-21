import Foundation

/// Средний вес за один день (если взвешивались несколько раз — берётся среднее).
struct DailyWeight: Identifiable, Hashable {
    let day: Date
    let weight: Double
    var id: Date { day }
}

/// Точка линии «среднее за 7 дней».
struct TrendPoint: Identifiable, Hashable {
    let day: Date
    let average: Double
    var id: Date { day }
}

/// Оценка темпа снижения веса.
enum PaceStatus {
    case onTrack
    case tooSlow
    case tooFast
    case notEnoughData

    var emoji: String {
        switch self {
        case .onTrack: return "🟢"
        case .tooSlow: return "🟡"
        case .tooFast: return "🔴"
        case .notEnoughData: return "⚪️"
        }
    }

    var title: String {
        switch self {
        case .onTrack: return "Цель выполняется"
        case .tooSlow: return "Слишком медленно"
        case .tooFast: return "Слишком быстро"
        case .notEnoughData: return "Мало данных"
        }
    }
}

/// Период для графиков и статистики.
enum ChartPeriod: String, CaseIterable, Identifiable {
    case week
    case month
    case quarter
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: return "7 дн"
        case .month: return "30 дн"
        case .quarter: return "90 дн"
        case .all: return "Всё"
        }
    }

    var days: Int? {
        switch self {
        case .week: return 7
        case .month: return 30
        case .quarter: return 90
        case .all: return nil
        }
    }

    /// Начало периода. Для «Всё» — nil (без ограничения).
    func startDate(relativeTo now: Date = .now) -> Date? {
        guard let days else { return nil }
        let today = Calendar.current.startOfDay(for: now)
        return Calendar.current.date(byAdding: .day, value: -(days - 1), to: today)
    }
}

/// Все расчёты по весу. Главное правило: прогресс оценивается
/// по среднему за 7 дней, а не по одному взвешиванию.
enum WeightAnalytics {
    private static var calendar: Calendar { Calendar.current }

    /// Группирует взвешивания по дням. Результат отсортирован от старых к новым.
    static func dailyWeights(from entries: [WeightEntry]) -> [DailyWeight] {
        let groups = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        return groups
            .map { day, items in
                let total = items.reduce(0.0) { $0 + $1.weight }
                return DailyWeight(day: day, weight: total / Double(items.count))
            }
            .sorted { $0.day < $1.day }
    }

    /// Среднее за 7 дней, заканчивающихся указанным днём (включительно).
    static func rollingAverage(endingOn day: Date, daily: [DailyWeight], window: Int = 7) -> Double? {
        let end = calendar.startOfDay(for: day)
        guard let start = calendar.date(byAdding: .day, value: -(window - 1), to: end) else { return nil }
        let values = daily.filter { $0.day >= start && $0.day <= end }.map(\.weight)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Линия среднего за 7 дней для каждого дня, когда было взвешивание.
    static func trend(daily: [DailyWeight]) -> [TrendPoint] {
        daily.compactMap { point in
            rollingAverage(endingOn: point.day, daily: daily).map { TrendPoint(day: point.day, average: $0) }
        }
    }

    /// Изменение СРЕДНЕГО веса за указанное число дней.
    /// Сравнивает среднее на последний день с данными и среднее примерно `days` дней назад.
    /// Если в тот момент данных нет (пропуск больше недели) — возвращает nil.
    static func change(overDays days: Int, daily: [DailyWeight]) -> Double? {
        guard let last = daily.last,
              let current = rollingAverage(endingOn: last.day, daily: daily),
              let target = calendar.date(byAdding: .day, value: -days, to: last.day),
              let earliestAllowed = calendar.date(byAdding: .day, value: -7, to: target),
              let base = daily.last(where: { $0.day <= target }),
              base.day >= earliestAllowed,
              let baseAverage = rollingAverage(endingOn: base.day, daily: daily)
        else { return nil }
        return current - baseAverage
    }

    /// Оценка недельного темпа. weeklyChange < 0 — вес снижается.
    static func status(weeklyChange: Double?, goals: Goals) -> PaceStatus {
        guard let weeklyChange else { return .notEnoughData }
        let loss = -weeklyChange
        if loss < goals.paceMin { return .tooSlow }
        if loss > goals.paceMax { return .tooFast }
        return .onTrack
    }

    /// Понятный текст к оценке. Без медицинских выводов — только наблюдение и подсказка.
    static func message(status: PaceStatus, weeklyChange: Double?, goals: Goals) -> String {
        let range = "\(Fmt.number(goals.paceMin))–\(Fmt.number(goals.paceMax)) кг/нед"
        guard let weeklyChange else {
            return "Чтобы оценить темп, нужно взвешиваться хотя бы 8 дней подряд. Оценка строится по среднему за 7 дней, а не по одному измерению."
        }
        let loss = Fmt.number(abs(weeklyChange), digits: 2)
        switch status {
        case .onTrack:
            return "Средний вес снижается на \(loss) кг/нед. Это соответствует цели \(range)."
        case .tooSlow:
            if weeklyChange >= 0 {
                return "Средний вес за неделю не снизился. Не меняй план из-за одной недели: проверь фактическое потребление калорий и посмотри на талию."
            }
            return "Средний вес снижается на \(loss) кг/нед — медленнее цели \(range). Если так будет 2–3 недели, проверь калории и шаги."
        case .tooFast:
            return "Средний вес снижается на \(loss) кг/нед — быстрее цели \(range). Проверь, хватает ли калорий и белка, чтобы сохранить мышцы и силу."
        case .notEnoughData:
            return "Недостаточно данных для оценки."
        }
    }
}
