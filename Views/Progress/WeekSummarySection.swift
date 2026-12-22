import SwiftUI
import Charts

/// Неделя на вкладке «Прогресс»: калории по дням против нормы, сводка и разбор недели.
struct WeekSummarySection: View {
    let meals: [MealEntry]
    let workouts: [Workout]
    let water: [WaterEntry]
    let weights: [WeightEntry]
    let goals: Goals

    /// 0 — текущая неделя, −1 — прошлая и т.д.
    @State private var weekOffset = 0

    var body: some View {
        let current = WeekSummary.weekStart(for: .now)
        let start = Calendar.current.date(byAdding: .day, value: 7 * weekOffset, to: current) ?? current
        let summary = WeekSummary.make(
            weekStart: start, meals: meals, workouts: workouts, water: water, weights: weights, goals: goals
        )

        Section {
            HStack {
                Button {
                    weekOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Предыдущая неделя")
                Spacer()
                Text(summary.rangeTitle)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    weekOffset += 1
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(weekOffset >= 0)
                .accessibilityLabel("Следующая неделя")
            }
            .buttonStyle(.borderless)

            Chart {
                ForEach(summary.days) { day in
                    BarMark(
                        x: .value("День", day.day, unit: .day),
                        y: .value("Ккал", day.kcal)
                    )
                    .foregroundStyle(barColor(day.kcal))
                    .cornerRadius(6)
                }
                RuleMark(y: .value("Норма", goals.calories))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .top, alignment: .leading) {
                        Text("норма \(Fmt.int(goals.calories))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.short), centered: true)
                }
            }
            .frame(height: 170)
            .padding(.vertical, 4)
            .accessibilityLabel("Калории по дням недели и норма")

            HStack {
                stat("ккал в среднем", summary.averageKcal.map { Fmt.int($0) } ?? "—")
                stat("тренировок", "\(summary.workouts)")
                stat("дней воды", "\(summary.waterGoalDays)/7")
            }

            VStack(alignment: .leading, spacing: 6) {
                Label("Разбор недели", systemImage: "doc.text.magnifyingglass")
                    .font(.headline)
                ForEach(summary.report, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Неделя")
        } footer: {
            Text("Столбик — съедено за день; пунктир — твоя норма калорий.")
        }
    }

    private func barColor(_ kcal: Double) -> Color {
        let goal = Double(goals.calories)
        guard goal > 0, kcal > 0 else { return .secondary }
        if abs(kcal - goal) <= goal * 0.1 { return Theme.positive }
        return kcal > goal ? Theme.calories : Theme.protein
    }

    private func stat(_ caption: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
