import SwiftUI
import Charts

/// График талии: точка — замер за день, линия соединяет замеры.
struct WaistChartView: View {
    let points: [WaistPoint]
    var height: CGFloat = 220

    var body: some View {
        if points.count < 2 {
            VStack(spacing: 4) {
                Text("Недостаточно данных")
                    .font(.subheadline.weight(.semibold))
                Text("Для графика нужно минимум два замера за период.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: height)
        } else {
            Chart {
                ForEach(points) { point in
                    LineMark(
                        x: .value("Дата", point.day, unit: .day),
                        y: .value("Талия", point.centimeters)
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .foregroundStyle(Theme.waist)

                    PointMark(
                        x: .value("Дата", point.day, unit: .day),
                        y: .value("Талия", point.centimeters)
                    )
                    .symbolSize(40)
                    .foregroundStyle(Theme.waist)
                }
            }
            .chartYScale(domain: yDomain)
            .frame(height: height)
        }
    }

    /// Диапазон оси Y с запасом в 1 см, чтобы линия не «прилипала» к краям.
    private var yDomain: ClosedRange<Double> {
        let values = points.map(\.centimeters)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        return (low - 1).rounded(.down)...(high + 1).rounded(.up)
    }
}

#Preview {
    let start = Calendar.current.startOfDay(for: .now)
    let points = (0..<6).map { index in
        WaistPoint(
            day: Calendar.current.date(byAdding: .day, value: -7 * (5 - index), to: start) ?? start,
            centimeters: 114 - Double(index) * 0.5
        )
    }
    return WaistChartView(points: points)
        .padding()
}
