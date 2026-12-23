import SwiftUI
import Charts

/// Блок «Сила» на «Прогрессе»: самые частые упражнения с весом, рекорд, изменение за период
/// и маленький график. Нажатие открывает полную историю упражнения. Только просмотр.
struct StrengthSection: View {
    let rows: [StrengthRow]

    var body: some View {
        Section {
            if rows.isEmpty {
                Text("Графики появятся после завершённых тренировок с рабочим весом.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    NavigationLink {
                        ExerciseHistoryView(exerciseKey: row.key, exerciseName: row.name, unit: row.unit)
                    } label: {
                        rowView(row)
                    }
                    .accessibilityIdentifier("strength-\(row.key)")
                }
            }
        } header: {
            Text("Сила")
        } footer: {
            Text("Изменение — оценка разового максимума (формула Эпли, приблизительно) в последней тренировке периода против первой. Если повторений больше 12, берётся рабочий вес.")
        }
    }

    private func rowView(_ row: StrengthRow) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                if let best = row.best {
                    Text("Рекорд: \(Fmt.compact(best.topWeight)) \(row.unit) × \(best.topReps)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let change = row.periodChangePercent {
                    Text("\(StrengthProgress.changeText(change)) за период")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(change > 0.5 ? Theme.positive : .secondary)
                } else {
                    Text("Мало тренировок за период")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 8)
            if row.points.count >= 2 {
                sparkline(row)
                    .frame(width: 96, height: 40)
            }
        }
        .padding(.vertical, 2)
    }

    private func sparkline(_ row: StrengthRow) -> some View {
        let points = Array(row.points.suffix(12).enumerated())
        return Chart(points, id: \.offset) { item in
            LineMark(
                x: .value("№", item.offset),
                y: .value("Сила", StrengthRow.value(item.element))
            )
            .interpolationMethod(.monotone)
            .foregroundStyle(Theme.accent)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
        .accessibilityHidden(true)
    }
}
