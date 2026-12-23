import SwiftUI
import SwiftData
import Charts

/// Вкладка «Прогресс»: серия дней, выводы, вес, талия, тренировки, сила по упражнениям и питание за выбранный период.
/// Только просмотр: всё считается по уже сохранённым записям.
struct ProgressOverviewView: View {
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query(sort: \WaistEntry.date) private var waists: [WaistEntry]
    @Query(filter: #Predicate<Workout> { $0.isFinished == true }, sort: \Workout.date)
    private var workouts: [Workout]
    @Query(sort: \MealEntry.date) private var meals: [MealEntry]
    @Query private var settings: [UserSettings]
    @Query private var water: [WaterEntry]
    @Query private var activity: [DailyActivity]

    @State private var period: ChartPeriod = .month
    @State private var report: SharedFile?
    @State private var reportError: String?

    var body: some View {
        let start = ProgressSummary.start(of: period)
        let days = period.days ?? 30
        let goals = Goals(settings: settings.first)

        List {
            StreakSection(days: activeDays)

            WeekSummarySection(meals: meals, workouts: workouts, water: water, weights: weights, goals: goals)

            Section {
                Picker("Период", selection: $period) {
                    ForEach(ProgressSummary.periods) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            insightsSection(start: start, days: days, goals: goals)
            weightSection(days: days)
            waistSection(days: days)
            workoutSection(start: start, days: days)
            StrengthSection(rows: StrengthProgress.rows(StrengthProgress.items(from: workouts), since: start))
            nutritionSection(start: start, goals: goals)
        }
        .midnightList()
        .navigationTitle("Прогресс")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    makeReport(start: start, days: days, goals: goals)
                } label: {
                    Label("PDF-отчёт", systemImage: "doc.richtext")
                }
                .accessibilityIdentifier("progress-pdf-report")
            }
        }
        .sheet(item: $report) { file in
            ShareSheet(items: [file.url])
                .presentationDetents([.medium, .large])
        }
        .alert("Не удалось создать отчёт", isPresented: Binding(get: { reportError != nil }, set: { if !$0 { reportError = nil } })) {
            Button("OK", role: .cancel) { reportError = nil }
        } message: {
            Text(reportError ?? "")
        }
    }

    // MARK: - PDF-отчёт

    /// Собирает PDF за выбранный период во временную папку и открывает «Поделиться».
    private func makeReport(start: Date, days: Int, goals: Goals) {
        let daily = WeightAnalytics.dailyWeights(from: weights)
        let waistPoints = WaistAnalytics.dailyPoints(from: waists)
        let steps = activity.filter { $0.day >= start && $0.steps > 0 }.map(\.steps)
        let input = ProgressReportInput(
            periodDays: days,
            start: start,
            goals: goals,
            insights: ProgressInsights.make(insightInput(start: start, days: days, goals: goals)),
            weightAverage: daily.last.flatMap { WeightAnalytics.rollingAverage(endingOn: $0.day, daily: daily) },
            weightChange: WeightAnalytics.change(overDays: days, daily: daily),
            waistLast: waistPoints.last?.centimeters,
            waistChange: WaistAnalytics.change(overDays: days, points: waistPoints),
            workouts: workouts.filter { $0.date >= start }.map {
                ReportWorkoutRow(date: $0.date, title: $0.title, sets: $0.completedSetsCount, volume: ProgressSummary.volume(of: $0))
            },
            days: ProgressReport.dayRows(meals, since: start),
            averageSteps: steps.isEmpty ? nil : steps.reduce(0, +) / steps.count
        )
        let data = ProgressReportRenderer.pdf(ProgressReport.content(input))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(ProgressReport.fileName(periodDays: days))
        do {
            try data.write(to: url, options: .atomic)
            report = SharedFile(url: url)
        } catch {
            reportError = error.localizedDescription
        }
    }

    // MARK: - Серия и выводы

    /// Дни, в которых есть хоть одна запись.
    private var activeDays: Set<Date> {
        let dates = meals.map(\.date) + workouts.map(\.date) + weights.map(\.date) + water.map(\.date)
        return ProgressStreak.activeDays(dates)
    }

    private func insightInput(start: Date, days: Int, goals: Goals) -> ProgressInsightInput {
        let previousStart = Calendar.current.date(byAdding: .day, value: -days, to: start) ?? start
        let steps = activity.filter { $0.day >= start && $0.steps > 0 }.map(\.steps)
        return ProgressInsightInput(
            periodDays: days,
            goal: BodyGoal(rawValue: settings.first?.goalRaw ?? ""),
            weightChange: WeightAnalytics.change(overDays: days, daily: WeightAnalytics.dailyWeights(from: weights)),
            nutrition: ProgressSummary.nutritionStats(meals, since: start),
            goals: goals,
            workouts: workouts.filter { $0.date >= start }.count,
            previousWorkouts: workouts.filter { $0.date >= previousStart && $0.date < start }.count,
            averageSteps: steps.isEmpty ? nil : steps.reduce(0, +) / steps.count
        )
    }

    private func insightsSection(start: Date, days: Int, goals: Goals) -> some View {
        let insights = ProgressInsights.make(insightInput(start: start, days: days, goals: goals))

        return Section {
            if insights.isEmpty {
                Text("Пока мало записей для выводов. Записывай еду, вес и тренировки — выводы появятся здесь.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(insights) { insight in
                    Label {
                        Text(insight.text)
                            .font(.subheadline)
                    } icon: {
                        Image(systemName: icon(for: insight.kind))
                            .foregroundStyle(color(for: insight.kind))
                    }
                }
            }
        } header: {
            Text("Выводы за \(period.title)")
        } footer: {
            Text("Подсказки по записям дневника, без AI. Это ориентиры, а не медицинские рекомендации.")
        }
    }

    private func icon(for kind: ProgressInsight.Kind) -> String {
        switch kind {
        case .good: return "checkmark.circle.fill"
        case .attention: return "exclamationmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private func color(for kind: ProgressInsight.Kind) -> Color {
        switch kind {
        case .good: return Theme.positive
        case .attention: return Theme.calories
        case .info: return .secondary
        }
    }

    // MARK: - Вес

    private func weightSection(days: Int) -> some View {
        let daily = WeightAnalytics.dailyWeights(from: weights)
        let average = daily.last.flatMap { WeightAnalytics.rollingAverage(endingOn: $0.day, daily: daily) }
        let change = WeightAnalytics.change(overDays: days, daily: daily)

        return Section("Вес") {
            NavigationLink {
                WeightView()
            } label: {
                if daily.isEmpty {
                    Text("Взвешиваний пока нет")
                        .foregroundStyle(.secondary)
                } else {
                    metricRow(
                        value: Fmt.kg(average),
                        caption: "среднее за 7 дней",
                        change: change.map { Fmt.signedKg($0) } ?? "мало данных"
                    )
                }
            }
        }
    }

    // MARK: - Талия

    private func waistSection(days: Int) -> some View {
        let points = WaistAnalytics.dailyPoints(from: waists)
        let change = WaistAnalytics.change(overDays: days, points: points)

        return Section("Талия") {
            NavigationLink {
                WaistView()
            } label: {
                if let last = points.last {
                    metricRow(
                        value: Fmt.cm(last.centimeters),
                        caption: "последний замер · \(Fmt.shortDate(last.day))",
                        change: change.map { Fmt.signedCm($0) } ?? "мало данных"
                    )
                } else {
                    Text("Замеров пока нет")
                        .foregroundStyle(.secondary)
                }
            }
            NavigationLink {
                BodyFatView()
            } label: {
                Label("Процент жира по замерам", systemImage: "percent")
            }
            .accessibilityIdentifier("body-fat-link")
        }
    }

    // MARK: - Тренировки

    private func workoutSection(start: Date, days: Int) -> some View {
        let stats = ProgressSummary.workoutStats(workouts, since: start, days: days)
        let weekly = ProgressSummary.weeklyVolume(workouts, since: start)

        return Section {
            if stats.workouts == 0 {
                Text("За этот период тренировок нет")
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Тренировок", value: "\(stats.workouts)")
                LabeledContent("В неделю", value: Fmt.number(stats.perWeek))
                LabeledContent("Подходов", value: "\(stats.sets)")
                LabeledContent("Объём", value: "\(Fmt.int(stats.volume)) кг")
                if weekly.count >= 2 {
                    Chart(weekly) { week in
                        BarMark(
                            x: .value("Неделя", week.weekStart, unit: .weekOfYear),
                            y: .value("Объём", week.volume)
                        )
                        .foregroundStyle(Theme.accent)
                    }
                    .frame(height: 140)
                    .padding(.vertical, 4)
                    .accessibilityLabel("Объём тренировок по неделям")
                }
            }
        } header: {
            Text("Тренировки")
        } footer: {
            Text("Объём — сумма «вес × повторения» по выполненным подходам. Графики отдельных упражнений — в блоке «Сила» ниже.")
        }
    }

    // MARK: - Питание

    private func nutritionSection(start: Date, goals: Goals) -> some View {
        let stats = ProgressSummary.nutritionStats(meals, since: start)

        return Section {
            if stats.daysLogged == 0 {
                Text("За этот период записей о еде нет")
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Дней с записями", value: "\(stats.daysLogged)")
                LabeledContent("Калории в среднем", value: "\(Fmt.int(stats.averageKcal)) из \(Fmt.int(goals.calories)) ккал")
                LabeledContent("Белок в среднем", value: "\(Fmt.int(stats.averageProtein)) из \(goals.protein) г")
            }
        } header: {
            Text("Питание")
        } footer: {
            Text("Средние считаются только по дням, когда были записи. Значения приблизительные.")
        }
    }

    // MARK: - Общее

    private func metricRow(value: String, caption: String, change: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.title3.weight(.semibold).monospacedDigit())
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(change)
                    .font(.subheadline.monospacedDigit())
                Text("за период")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
