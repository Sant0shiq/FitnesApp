import SwiftUI
import SwiftData
import Charts

/// История одного упражнения: рекорды, график рабочего веса и все подходы по тренировкам.
/// Только просмотр — ничего не меняет.
struct ExerciseHistoryView: View {
    @Environment(\.modelContext) private var context

    let exerciseKey: String
    let exerciseName: String
    let unit: String

    @State private var sessions: [ExerciseSession] = []
    @State private var isLoaded = false
    @State private var loadError: String?

    var body: some View {
        List {
            if let loadError {
                Section {
                    Label(loadError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            } else if isLoaded && sessions.isEmpty {
                Section {
                    Text("Истории пока нет. Она появится после первой завершённой тренировки с этим упражнением.")
                        .foregroundStyle(.secondary)
                }
            } else {
                if let summary = ExerciseHistory.summary(of: sessions) {
                    recordsSection(summary)
                }
                if chartPoints.count >= 2 {
                    chartSection
                }
                ForEach(sessions) { session in
                    sessionSection(session)
                }
            }
        }
        .midnightList()
        .navigationTitle(exerciseName)
        .navigationBarTitleDisplayMode(.inline)
        .task { load() }
    }

    // MARK: - Разделы

    private func recordsSection(_ summary: ExerciseHistorySummary) -> some View {
        Section("Рекорды") {
            LabeledContent("Лучший подход") {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Fmt.setLine(weight: summary.bestWeight, reps: summary.bestWeightReps, rir: nil, unit: unit))
                        .font(.body.monospacedDigit())
                    Text(Fmt.shortDate(summary.bestWeightDate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let estimate = summary.bestEstimatedMax, let date = summary.bestEstimatedMaxDate {
                LabeledContent("Оценка 1ПМ") {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("≈ \(Fmt.number(estimate)) \(unit)")
                            .font(.body.monospacedDigit())
                        Text(Fmt.shortDate(date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            LabeledContent("Тренировок", value: "\(summary.sessionsCount)")
            if summary.bestEstimatedMax != nil {
                Text("1ПМ — приблизительная оценка разового максимума по формуле Эпли, а не измерение.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var chartSection: some View {
        Section("Рабочий вес") {
            Chart(chartPoints) { point in
                LineMark(
                    x: .value("Дата", point.date, unit: .day),
                    y: .value("Вес", point.weight)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(Theme.accent)
                PointMark(
                    x: .value("Дата", point.date, unit: .day),
                    y: .value("Вес", point.weight)
                )
                .foregroundStyle(Theme.accent)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
            .padding(.vertical, 4)
            .accessibilityLabel("График самого тяжёлого подхода по тренировкам")
        }
    }

    private func sessionSection(_ session: ExerciseSession) -> some View {
        Section {
            ForEach(session.sets) { set in
                HStack {
                    Text("\(set.setNumber)")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, alignment: .leading)
                    Text(Fmt.setLine(weight: set.weight, reps: set.reps, rir: set.rir, unit: unit))
                        .font(.body.monospacedDigit())
                }
            }
        } header: {
            Text("\(Fmt.longDay(session.date).capitalized) · \(session.workoutTitle)")
                .textCase(nil)
        }
    }

    // MARK: - Данные

    /// Самый тяжёлый подход каждой тренировки, от старых к новым. Подходы без веса не рисуются.
    private var chartPoints: [ChartPoint] {
        sessions.reversed().compactMap { session in
            guard let top = session.topSet, top.weight > 0 else { return nil }
            return ChartPoint(id: session.id, date: session.date, weight: top.weight)
        }
    }

    private func load() {
        do {
            sessions = try ExerciseHistory.sessions(forKey: exerciseKey, in: context)
            loadError = nil
        } catch {
            loadError = "Не удалось загрузить историю: \(error.localizedDescription)"
        }
        isLoaded = true
    }
}

private struct ChartPoint: Identifiable {
    let id: Int
    let date: Date
    let weight: Double
}

/// Строка «История упражнения» в разделе упражнения (идущая и прошлая тренировка).
struct ExerciseHistoryLink: View {
    let item: WorkoutExercise

    var body: some View {
        NavigationLink {
            ExerciseHistoryView(exerciseKey: item.exerciseKey, exerciseName: item.exerciseName, unit: item.unit)
        } label: {
            Label("История упражнения", systemImage: "chart.line.uptrend.xyaxis")
                .font(.subheadline)
        }
        .accessibilityIdentifier("exercise-history-\(item.exerciseKey)")
    }
}
