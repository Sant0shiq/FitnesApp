import SwiftUI
import SwiftData

/// Главный экран: переключатель «Вчера / Сегодня / Завтра», норма, плитки, добавки
/// и хронология дня. Кнопка «+» — быстро добавить еду, воду или вес в выбранный день.
struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    /// Начало текущего дня. RootTabView передаёт новое значение после полуночи.
    private let today: Date
    /// Выбранный день относительно сегодня: −1 вчера, 0 сегодня, 1 завтра.
    @State private var dayOffset = 0
    @State private var foodPicker: FoodPickerRequest?
    @State private var showAddWeight = false
    @State private var waterAdded = false
    @State private var showAssistant = false
    @AppStorage(VoiceAssistantLauncher.pendingKey) private var assistantPending = false

    init(today: Date = Calendar.current.startOfDay(for: .now)) {
        self.today = Calendar.current.startOfDay(for: today)
    }

    private var selectedDay: Date { DayRange.shift(today, byDays: dayOffset) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    DashboardDayContent(day: selectedDay, isToday: dayOffset == 0) { type in
                        foodPicker = FoodPickerRequest(day: selectedDay, mealType: type)
                    }
                    .id(selectedDay)
                }
                .padding(.horizontal, Theme.padding)
                .padding(.bottom, 96)
            }
            .background(MidnightBackground())
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottomTrailing) {
                VStack(spacing: 12) {
                    assistantButton
                    addButton
                }
                .padding(.trailing, Theme.padding + 4)
                .padding(.bottom, 16)
            }
            .sheet(item: $foodPicker) { request in
                FoodPickerView(day: request.day, mealType: request.mealType)
            }
            .sheet(isPresented: $showAssistant) {
                VoiceAssistantView()
            }
            .sheet(isPresented: $showAddWeight) {
                WeightEditorView(lastWeight: weights.first?.weight)
            }
            .sensoryFeedback(.success, trigger: waterAdded)
            .onAppear(perform: openAssistantIfRequested)
            .onChange(of: assistantPending) { _, _ in openAssistantIfRequested() }
        }
    }

    // MARK: - Заголовок и дни

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DayRange.isToday(selectedDay) ? "Сегодня" : Fmt.longDay(selectedDay).capitalized)
                .font(.system(size: 34, weight: .bold))
                .padding(.top, 12)
            HStack(spacing: 0) {
                dayTab(offset: -1, title: "Вчера")
                dayTab(offset: 0, title: "Сегодня")
                dayTab(offset: 1, title: "Завтра")
            }
        }
    }

    private func dayTab(offset: Int, title: String) -> some View {
        let day = DayRange.shift(today, byDays: offset)
        let selected = dayOffset == offset
        return Button {
            withAnimation(.snappy) { dayOffset = offset }
        } label: {
            VStack(spacing: 6) {
                Text("\(title), \(day.formatted(.dateTime.day(.twoDigits).month(.twoDigits)))")
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Capsule()
                    .fill(selected ? Theme.accent : Color.clear)
                    .frame(height: 3)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Голосовой помощник и кнопка «+»

    private func openAssistantIfRequested() {
        guard assistantPending else { return }
        assistantPending = false
        showAssistant = true
    }

    /// Еда, вода, вес и подходы одной фразой (запись после подтверждения).
    private var assistantButton: some View {
        Button {
            showAssistant = true
        } label: {
            Image(systemName: "mic.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.15)))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Голосовой помощник")
        .accessibilityIdentifier("dashboard-voice")
    }

    private var addButton: some View {
        Menu {
            ForEach(MealType.allCases) { type in
                Button {
                    foodPicker = FoodPickerRequest(day: selectedDay, mealType: type)
                } label: {
                    Label(type.title, systemImage: type.systemImage)
                }
            }
            Divider()
            Button {
                if WaterService.add(250, to: selectedDay, in: context) { waterAdded.toggle() }
            } label: {
                Label("Вода +250 мл", systemImage: "drop.fill")
            }
            Button {
                showAddWeight = true
            } label: {
                Label("Вес", systemImage: "scalemass.fill")
            }
        } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 60, height: 60)
                .background(Theme.accent, in: Circle())
                .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
        }
        .accessibilityLabel("Добавить")
        .accessibilityIdentifier("dashboard-add")
    }
}

/// Какой день и приём пищи открыть в выборе продукта.
private struct FoodPickerRequest: Identifiable {
    let day: Date
    let mealType: MealType
    var id: String { "\(day.timeIntervalSince1970)-\(mealType.rawValue)" }
}

/// Содержимое выбранного дня. Запросы пересоздаются при смене дня (`.id(day)`).
private struct DashboardDayContent: View {
    @Query(sort: \WaistEntry.date, order: .reverse) private var waists: [WaistEntry]
    @Query private var settings: [UserSettings]
    @Query private var meals: [MealEntry]
    @Query private var water: [WaterEntry]
    @Query private var activity: [DailyActivity]
    @Query private var workouts: [Workout]
    @AppStorage(HunterSettings.enabledKey) private var hunterEnabled = true

    private let day: Date
    private let isToday: Bool
    private let onAddMeal: (MealType) -> Void

    init(day: Date, isToday: Bool, onAddMeal: @escaping (MealType) -> Void) {
        self.onAddMeal = onAddMeal
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: day)
        self.day = start
        self.isToday = isToday
        _meals = Query(filter: #Predicate<MealEntry> { $0.date >= start && $0.date < end }, sort: \MealEntry.date)
        _water = Query(filter: #Predicate<WaterEntry> { $0.date >= start && $0.date < end })
        _activity = Query(filter: #Predicate<DailyActivity> { $0.day >= start && $0.day < end })
        _workouts = Query(filter: #Predicate<Workout> { $0.date >= start && $0.date < end }, sort: \Workout.date)
    }

    var body: some View {
        let model = DashboardViewModel(
            waists: waists,
            mealsToday: meals,
            waterToday: water,
            activityToday: activity,
            workoutsToday: workouts,
            goals: Goals(settings: settings.first)
        )

        VStack(alignment: .leading, spacing: 16) {
            if isToday && (settings.first?.goalRaw.isEmpty ?? true) {
                normPrompt
            }
            if isToday && hunterEnabled {
                HunterCard()
            }
            NutritionOverview(meals: meals, goals: model.goals, onAdd: onAddMeal)
            ActivityWeekCard(day: day)
            tilesGrid(model)
            SupplementsTodayCard(today: day)
            timelineSection
        }
    }

    // MARK: - Хронология

    private var timelineSection: some View {
        let items = DayTimeline.items(meals: meals, workouts: workouts, water: water)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Хронология")
                .font(.title3.weight(.bold))
                .padding(.top, 4)
            if items.isEmpty {
                Text(isToday ? "Пока пусто. Нажми «+», чтобы добавить еду или воду." : "В этот день записей нет.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                ForEach(items) { item in
                    timelineRow(item)
                }
            }
        }
    }

    private func timelineRow(_ item: TimelineItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                Image(systemName: icon(item.kind))
                    .font(.subheadline)
                    .foregroundStyle(tint(item.kind))
                    .frame(width: 28, height: 28)
                Text(item.time.formatted(.dateTime.hour().minute()))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(width: 44)

            Group {
                if let workout = item.workout {
                    NavigationLink {
                        WorkoutDetailView(workout: workout)
                    } label: {
                        timelineCard(item, chevron: true)
                    }
                    .buttonStyle(.plain)
                } else {
                    timelineCard(item, chevron: false)
                }
            }
        }
    }

    private func timelineCard(_ item: TimelineItem, chevron: Bool) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.headline)
                Text(item.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let n = item.nutrition {
                    HStack(spacing: 14) {
                        Label("\(Fmt.int(n.kcal)) ккал", systemImage: "flame.fill")
                            .foregroundStyle(Theme.calories)
                        Text("Б \(Fmt.int(n.protein)) · Ж \(Fmt.int(n.fat)) · У \(Fmt.int(n.carbs))")
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption.monospacedDigit())
                }
            }
            Spacer(minLength: 0)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .card()
    }

    private func icon(_ kind: TimelineItem.Kind) -> String {
        switch kind {
        case .meal(let type): return type.systemImage
        case .workout: return "dumbbell.fill"
        case .water: return "drop.fill"
        }
    }

    private func tint(_ kind: TimelineItem.Kind) -> Color {
        switch kind {
        case .meal: return Theme.calories
        case .workout: return Theme.accent
        case .water: return Theme.water
        }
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
