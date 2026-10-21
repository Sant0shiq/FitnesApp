import SwiftUI
import Charts

/// График веса: точки — отдельные дни, линия — среднее за 7 дней.
struct WeightChartView: View {
    let daily: [DailyWeight]
    let trend: [TrendPoint]
    var height: CGFloat = 220
    /// Компактный режим для главного экрана: без легенды и оси Y.
    var compact: Bool = false

    var body: some View {
        if daily.isEmpty {
            Text("Пока нет данных для графика")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: height)
        } else {
            Chart {
                ForEach(daily) { point in
                    PointMark(
                        x: .value("Дата", point.day, unit: .day),
                        y: .value("Вес", point.weight)
                    )
                    .foregroundStyle(by: .value("Серия", "Вес"))
                    .symbolSize(compact ? 18 : 30)
                }
                ForEach(trend) { point in
                    LineMark(
                        x: .value("Дата", point.day, unit: .day),
                        y: .value("Вес", point.average)
                    )
                    .foregroundStyle(by: .value("Серия", "Среднее 7 дн"))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: compact ? 2.5 : 3, lineCap: .round))
                }
            }
            .chartForegroundStyleScale([
                "Вес": Color.gray.opacity(0.7),
                "Среднее 7 дн": Theme.accent
            ])
            .chartYScale(domain: yDomain)
            .chartLegend(compact ? .hidden : .visible)
            .chartYAxis(compact ? .hidden : .automatic)
            .frame(height: height)
        }
    }

    /// Диапазон оси Y с небольшим запасом, чтобы график не «прилипал» к краям.
    private var yDomain: ClosedRange<Double> {
        let values = daily.map(\.weight) + trend.map(\.average)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        return (low - 0.5).rounded(.down)...(high + 0.5).rounded(.up)
    }
}
