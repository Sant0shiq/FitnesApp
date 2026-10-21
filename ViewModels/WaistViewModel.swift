import Foundation

/// Цифры для экрана «Талия».
struct WaistViewModel {
    /// Последняя запись (по дате, затем по времени создания).
    let latest: WaistEntry?
    /// Все дни с замерами, от старых к новым.
    let points: [WaistPoint]
    /// Точки выбранного периода графика.
    let periodPoints: [WaistPoint]

    let changeFromPrevious: Double?
    let change7: Double?
    let change30: Double?

    init(entries: [WaistEntry], period: ChartPeriod, now: Date = .now) {
        latest = WaistAnalytics.sorted(entries).last
        points = WaistAnalytics.dailyPoints(from: entries)
        periodPoints = WaistAnalytics.points(points, in: period, now: now)
        changeFromPrevious = WaistAnalytics.changeFromPrevious(points: points)
        change7 = WaistAnalytics.change(overDays: 7, points: points)
        change30 = WaistAnalytics.change(overDays: 30, points: points)
    }

    var periodMin: Double? { periodPoints.map(\.centimeters).min() }
    var periodMax: Double? { periodPoints.map(\.centimeters).max() }
    /// Для линии графика нужно минимум два дня с замерами.
    var hasChartData: Bool { periodPoints.count >= 2 }
}
