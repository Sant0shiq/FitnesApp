import SwiftUI
import SwiftData

/// Главный экран «ТВОЙ ПРОГРЕСС».
struct DashboardView: View {
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \WaistEntry.date, order: .reverse) private var waists: [WaistEntry]
    @Query private var settings: [UserSettings]

    // Данные «за сегодня». Фильтр по дате задаётся в init.
    @Query private var mealsToday: [MealEntry]
    @Query private var waterToday: [WaterEntry]
    @Query private var activityToday: [DailyActivity]
    @Query private var workoutsToday: [Workout]

    @State private var showAddWeight = false

    /// Начало текущего дня (для карточки «Добавки сегодня»).
    private let today: Date

    /// - today: начало текущего дня. RootTabView передаёт новое значение,
    ///   когда наступает новый календарный день, и запросы «за сегодня» пересоздаются.
    init(today: Date = Calendar.current.startOfDay(for: .now)) {
        let startOfToday = Calendar.current.startOfDay(for: today)
        self.today = startOfToday
        _mealsToday = Query(filter: #Predicate<MealEntry> { $0.date >= startOfToday })
        _waterToday = Query(filter: #Predicate<WaterEntry> { $0.date >= startOfToday })
        _activityToday = Query(filter: #Predicate<DailyActivity> { $0.day >= startOfToday })
        _workoutsToday = Query(filter: #Predicate<Workout> { $0.date >= startOfToday })
    }

    var body: some View {
        let model = DashboardViewModel(
            weights: weights,
            waists: waists,
            mealsToday: mealsToday,
            waterToday: waterToday,
            activityToday: activityToday,
            workoutsToday: workoutsToday,
            goals: Goals(settings: settings.first)
        )

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if settings.first?.goalRaw.isEmpty ?? true {
                        normPrompt
                    }
                    weightCard(model)
                    tilesGrid(model)
                    nutritionCard(model)
                    SupplementsTodayCard(today: today)
                    progressCard(model)
                }
                .padding(.horizontal, Theme.padding)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddWeight) {
                WeightEditorView(lastWeight: weights.first?.weight)
            }
        }
    }

    // MARK: - Заголовок

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Fmt.longDay(.now).capitalized)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text("ТВОЙ ПРОГРЕСС")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .tracking(0.5)
        }
        .padding(.top, 12)
    }

    // MARK: - Анкета

    /// Пока анкета не заполнена — приглашение рассчитать норму.
    private var normPrompt: some View {
        NavigationLink {
            NormQuestionnaireView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "target")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Рассчитай свою норму")
                        .font(.headline)
                    Text("Цель, рост, вес и активность — и приложение посчитает калории и БЖУ")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("norm-prompt")
    }

    // MARK: - Вес

    private func weightCard(_ model: DashboardViewModel) -> some View {
        let weight = model.weight
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Вес", systemImage: "scalemass.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
                Spacer()
                PaceBadge(status: weight.status)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(weight.latest.map { Fmt.number($0.weight) } ?? "—")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("кг")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            if let latest = weight.latest, !weight.latestIsToday {
                Text("Последнее взвешивание: \(Fmt.dateTime(latest.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                metric("Среднее 7 дн", Fmt.kg(weight.average7))
                metric("За неделю", Fmt.signedKg(weight.change7))
            }

            HStack(spacing: 10) {
                Button {
                    showAddWeight = true
                } label: {
                    Label("Записать вес", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .foregroundStyle(.black)
                .controlSize(.large)

                NavigationLink {
                    WeightView()
                } label: {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.headline)
                        .frame(width: 24)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityLabel("Подробнее о весе")
            }
        }
        .card()
    }

    // MARK: - Плитки

    private func tilesGrid(_ model: DashboardViewModel) -> some View {
        let goals = model.goals
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            NavigationLink {
                WaistView()
            } label: {
                StatTile(
                    title: "Талия",
                    value: Fmt.cm(model.latestWaist),
                    subtitle: model.waistChange30 == nil ? "замер раз в неделю" : "за 30 дн: \(Fmt.signedCm(model.waistChange30))",
                    systemImage: "ruler",
                    tint: Theme.waist
                )
            }
            .buttonStyle(.plain)
            StatTile(
                title: "Шаги",
                value: model.stepsToday.map { Fmt.int($0) } ?? "—",
                subtitle: "цель \(Fmt.int(goals.stepsMin))–\(Fmt.int(goals.stepsMax))",
                systemImage: "figure.walk",
                tint: Theme.steps,
                progress: model.stepsToday.map { Double($0) / Double(max(goals.stepsMin, 1)) }
            )
            NavigationLink {
                WaterView()
            } label: {
                StatTile(
                    title: "Вода",
                    value: "\(Fmt.int(model.waterTodayMl)) / \(Fmt.int(goals.waterMl)) мл",
                    subtitle: model.waterTodayMl >= goals.waterMl ? "цель выполнена" : "осталось \(Fmt.int(goals.waterMl - model.waterTodayMl)) мл",
                    systemImage: "drop.fill",
                    tint: Theme.water,
                    progress: Double(model.waterTodayMl) / Double(max(goals.waterMl, 1))
                )
            }
            .buttonStyle(.plain)
            StatTile(
                title: "Тренировка",
                value: model.workoutToday?.title ?? "—",
                subtitle: workoutSubtitle(model.workoutToday),
                systemImage: "dumbbell.fill",
                tint: Theme.accent
            )
        }
    }

    private func workoutSubtitle(_ workout: Workout?) -> String {
        guard let workout else { return "сегодня не записана" }
        return workout.isFinished ? "завершена" : "в процессе"
    }

    // MARK: - Питание

    private func nutritionCard(_ model: DashboardViewModel) -> some View {
        let n = model.nutritionToday
        let goals = model.goals
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("Калории", systemImage: "flame.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.calories)
                Spacer()
                Text("\(Fmt.int(n.kcal)) / \(Fmt.int(goals.calories)) ккал")
                    .font(.headline.monospacedDigit())
            }
            ProgressBar(value: n.kcal / Double(max(goals.calories, 1)), tint: Theme.calories)

            MacroRow(title: "Белок", current: n.protein, goal: goals.protein, tint: Theme.protein)
            MacroRow(title: "Жиры", current: n.fat, goal: goals.fat, tint: Theme.fat)
            MacroRow(title: "Углеводы", current: n.carbs, goal: goals.carbs, tint: Theme.carbs)

            if !model.hasNutritionToday {
                Text("Сегодня еда ещё не записана")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    // MARK: - Прогресс за 30 дней

    private func progressCard(_ model: DashboardViewModel) -> some View {
        NavigationLink {
            WeightView()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Прогресс за 30 дней")
                        .font(.headline)
                    Spacer()
                    Text(Fmt.signedKg(model.weight.change30))
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                WeightChartView(
                    daily: model.weight.periodDaily,
                    trend: model.weight.periodTrend,
                    height: 150,
                    compact: true
                )
                HStack(spacing: 16) {
                    legendDot(color: .gray, text: "вес за день")
                    legendDot(color: Theme.accent, text: "среднее за 7 дней")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Мелкие элементы

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
        }
    }
}

#Preview {
    DashboardView()
        .modelContainer(for: AppSchema.models, inMemory: true)
        .preferredColorScheme(.dark)
}
