import Foundation

/// Готовит все цифры для экрана «Вес» из списка взвешиваний.
/// Это обычная структура: экран пересоздаёт её при каждом изменении данных,
/// поэтому цифры всегда актуальны.
struct WeightViewModel {
    /// Последнее взвешивание.
    let latest: WeightEntry?
    /// Взвешивания по дням и линия среднего — за всё время.
    let daily: [DailyWeight]
    let trend: [TrendPoint]
    /// То же самое, но только за выбранный период (для графика).
    let periodDaily: [DailyWeight]
    let periodTrend: [TrendPoint]

    /// Среднее за 7 дней на последний день с данными.
    let average7: Double?
    /// Изменение среднего за 7 / 30 / 90 дней.
    let change7: Double?
    let change30: Double?
    let change90: Double?
    /// Минимум и максимум за выбранный период (по отдельным взвешиваниям).
    let periodMin: Double?
    let periodMax: Double?

    let status: PaceStatus
    let statusMessage: String

    init(entries: [WeightEntry], period: ChartPeriod, goals: Goals, now: Date = .now) {
        latest = entries.max { $0.date < $1.date }

        daily = WeightAnalytics.dailyWeights(from: entries)
        trend = WeightAnalytics.trend(daily: daily)

        if let start = period.startDate(relativeTo: now) {
            periodDaily = daily.filter { $0.day >= start }
            periodTrend = trend.filter { $0.day >= start }
            let periodWeights = entries.filter { $0.date >= start }.map(\.weight)
            periodMin = periodWeights.min()
            periodMax = periodWeights.max()
        } else {
            periodDaily = daily
            periodTrend = trend
            periodMin = entries.map(\.weight).min()
            periodMax = entries.map(\.weight).max()
        }

        if let lastDay = daily.last?.day {
            average7 = WeightAnalytics.rollingAverage(endingOn: lastDay, daily: daily)
        } else {
            average7 = nil
        }
        change7 = WeightAnalytics.change(overDays: 7, daily: daily)
        change30 = WeightAnalytics.change(overDays: 30, daily: daily)
        change90 = WeightAnalytics.change(overDays: 90, daily: daily)

        status = WeightAnalytics.status(weeklyChange: change7, goals: goals)
        statusMessage = WeightAnalytics.message(status: status, weeklyChange: change7, goals: goals)
    }

    /// Было ли последнее взвешивание сегодня.
    var latestIsToday: Bool {
        guard let latest else { return false }
        return Calendar.current.isDateInToday(latest.date)
    }
}
