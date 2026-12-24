import SwiftUI
import SwiftData

/// Переход к прошлой тренировке из истории.
enum WorkoutRoute: Hashable {
    case detail(Workout)
    case plan(WorkoutPlan)
}

/// Вкладка «Тренировки»: сегодняшняя тренировка, выбор A/B/C, свои программы, последняя тренировка, история.
struct WorkoutsView: View {
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Workout> { $0.isFinished == true }, sort: \Workout.date, order: .reverse)
    private var finished: [Workout]
    @Query(filter: #Predicate<Workout> { $0.isFinished == false }, sort: \Workout.date, order: .reverse)
    private var active: [Workout]
    @Query(filter: #Predicate<WorkoutPlan> { $0.isArchived == false }, sort: \WorkoutPlan.position)
    private var plans: [WorkoutPlan]

    /// Выбранная программа. nil — предложенная по кругу.
    @State private var selectedCode: String?
    /// Открытая сейчас тренировка (экран тренировки).
    @State private var openedWorkout: Workout?
    /// Текст ошибки сохранения для пользователя.
    @State private var saveError: String?
    /// Тренировки, которые смахнули в истории: удаляются только после подтверждения.
    @State private var pendingDeletion: [Workout]?
    /// Окно «Новая программа» и введённое в нём название.
    @State private var showNewPlan = false
    @State private var newPlanTitle = ""
    /// Только что созданная программа — сразу открывается конструктор.
    @State private var createdPlan: WorkoutPlan?
    @State private var showBuilder = false

    var body: some View {
        let model = WorkoutsOverviewViewModel(finished: finished, active: active)

        NavigationStack {
            List {
                Section {
                    if let current = model.active {
                        activeCard(current)
                    } else {
                        startCard(model)
                    }
                } header: {
                    Text("Сегодня")
                }

                plansSection(canStart: model.active == nil)

                Section {
                    NavigationLink {
                        YogaListView()
                    } label: {
                        Label("Йога и растяжка", systemImage: "figure.yoga")
                    }
                    .accessibilityIdentifier("yoga")
                }

                if let last = model.lastFinished {
                    Section("Последняя тренировка") {
                        NavigationLink(value: WorkoutRoute.detail(last)) {
                            WorkoutHistoryRow(workout: last)
                        }
                    }
                }

                Section {
                    if finished.isEmpty {
                        Text("Завершённые тренировки появятся здесь.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(finished) { workout in
                            NavigationLink(value: WorkoutRoute.detail(workout)) {
                                WorkoutHistoryRow(workout: workout)
                            }
                            // Свайп только спрашивает: тренировка удаляется после «Удалить».
                            // Не `.onDelete`: он считает строку удалённой, и после «Отмена»
                            // повторный свайп по ней больше не открывал кнопку (UI-тест, CI 9 ноября).
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button {
                                    pendingDeletion = [workout]
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                    }
                } header: {
                    Text("История")
                } footer: {
                    if !finished.isEmpty {
                        Text("Нажми на тренировку, чтобы посмотреть подходы. Смахни влево, чтобы удалить.")
                    }
                }
            }
            .midnightList()
            .navigationTitle("Тренировки")
            .confirmDeletion(
                $pendingDeletion,
                title: "Удалить тренировку?",
                message: "Тренировка и все её подходы будут удалены без возможности восстановления."
            ) { workouts in
                deleteFinished(workouts)
            }
            .navigationDestination(for: WorkoutRoute.self) { route in
                switch route {
                case .detail(let workout):
                    WorkoutDetailView(workout: workout)
                case .plan(let plan):
                    PlanEditorView(plan: plan)
                }
            }
            .navigationDestination(item: $openedWorkout) { workout in
                WorkoutSessionView(workout: workout)
            }
            .navigationDestination(item: $createdPlan) { plan in
                PlanEditorView(plan: plan)
            }
            .alert("Новая программа", isPresented: $showNewPlan) {
                TextField("Например, Верх тела", text: $newPlanTitle)
                Button("Создать") { createPlan() }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Дальше добавишь упражнения, подходы и повторы.")
            }
            .alert("Не удалось сохранить", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
        }
    }

    // MARK: - Свои программы

    private func plansSection(canStart: Bool) -> some View {
        Section {
            ForEach(plans) { plan in
                HStack(spacing: 12) {
                    NavigationLink(value: WorkoutRoute.plan(plan)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.title)
                                .font(.body.weight(.semibold))
                            Text(planSubtitle(plan))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if canStart {
                        Button {
                            start(WorkoutPlanService.program(for: plan))
                        } label: {
                            Image(systemName: "play.circle.fill")
                                .font(.title2)
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.borderless)
                        .disabled(plan.orderedExercises.isEmpty)
                        .accessibilityLabel("Начать «\(plan.title)»")
                    }
                }
            }
            Button {
                showBuilder = true
            } label: {
                Label("Собрать программу под меня", systemImage: "wand.and.stars")
            }
            .accessibilityIdentifier("build-program")
            .sheet(isPresented: $showBuilder) { ProgramBuilderView() }
            Button {
                newPlanTitle = ""
                showNewPlan = true
            } label: {
                Label("Создать программу", systemImage: "plus.circle.fill")
            }
            .accessibilityIdentifier("new-plan")
        } header: {
            Text("Мои программы")
        } footer: {
            if plans.isEmpty {
                Text("Собери свою тренировку из упражнений справочника — она встанет рядом с A, B и C.")
            } else if !canStart {
                Text("Новую тренировку можно начать после завершения текущей.")
            }
        }
    }

    private func planSubtitle(_ plan: WorkoutPlan) -> String {
        var parts: [String] = []
        if !plan.focus.isEmpty { parts.append(plan.focus) }
        parts.append("упражнений: \(plan.orderedExercises.count)")
        let finishedCount = finished.filter { $0.templateCode == plan.code }.count
        if finishedCount > 0 { parts.append("выполнено: \(finishedCount)") }
        return parts.joined(separator: " · ")
    }

    private func createPlan() {
        do {
            createdPlan = try WorkoutPlanService.create(title: newPlanTitle, in: context)
        } catch let error as WorkoutPlanError {
            saveError = error.errorDescription
        } catch {
            saveError = "Программа не создана: не удалось сохранить. Попробуйте ещё раз."
        }
    }

    private func start(_ program: WorkoutProgram) {
        do {
            let workout = try WorkoutService.startWorkout(program: program, in: context)
            selectedCode = nil
            openedWorkout = workout
        } catch {
            saveError = "Тренировка не начата: не удалось сохранить. Попробуйте ещё раз."
        }
    }

    // MARK: - Карточки

    private func activeCard(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(workout.title, systemImage: "figure.strengthtraining.traditional")
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
                Spacer()
                Text("идёт")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.accent.opacity(0.15), in: Capsule())
                    .foregroundStyle(Theme.accent)
            }
            Text("Начата \(Fmt.dateTime(workout.date)) · выполнено подходов: \(workout.completedSetsCount)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                openedWorkout = workout
            } label: {
                Label("Продолжить тренировку", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .foregroundStyle(Theme.onAccent)
            .controlSize(.large)
        }
        .padding(.vertical, 6)
    }

    private func startCard(_ model: WorkoutsOverviewViewModel) -> some View {
        let code = selectedCode ?? model.suggestedCode
        let program = WorkoutPrograms.program(code: code)

        return VStack(alignment: .leading, spacing: 12) {
            if let done = model.finishedToday {
                Label("Сегодня уже выполнена: \(done.title)", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            }

            Picker("Программа", selection: Binding(
                get: { selectedCode ?? model.suggestedCode },
                set: { selectedCode = $0 }
            )) {
                ForEach(WorkoutPrograms.all) { item in
                    Text(item.code).tag(item.code)
                }
            }
            .pickerStyle(.segmented)

            if let program {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(program.title)
                            .font(.title3.weight(.bold))
                        if code == model.suggestedCode {
                            Text("по плану")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text(program.focus)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let last = model.lastDate(for: program.code) {
                        Text("Последний раз: \(Fmt.shortDate(last))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(program.exercises.enumerated()), id: \.offset) { index, item in
                        HStack {
                            Text("\(index + 1). \(exerciseName(item.key))")
                                .font(.subheadline)
                            Spacer()
                            Text("\(item.sets) × \(item.repMin)–\(item.repMax)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Button {
                    start(program)
                } label: {
                    Label("Начать тренировку", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .foregroundStyle(Theme.onAccent)
                .controlSize(.large)
            }
        }
        .padding(.vertical, 6)
    }

    /// Название из справочника (если упражнение переименуют — покажется новое).
    private func exerciseName(_ key: String) -> String {
        WorkoutService.exercise(forKey: key, in: context)?.name ?? WorkoutPrograms.defaultName(forKey: key)
    }

    private func deleteFinished(_ workouts: [Workout]) {
        do {
            for workout in workouts {
                try WorkoutService.delete(workout, in: context)
            }
        } catch {
            saveError = "Тренировка не удалена: не удалось сохранить. Попробуйте ещё раз."
        }
    }
}

/// Строка тренировки в истории.
struct WorkoutHistoryRow: View {
    let workout: Workout

    var body: some View {
        HStack(spacing: 12) {
            Text(WorkoutPrograms.badge(code: workout.templateCode, title: workout.title))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .frame(width: 40, height: 40)
                .background(Theme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var subtitle: String {
        var parts = [Fmt.dateTime(workout.date), "подходов: \(workout.completedSetsCount)"]
        if let minutes = workout.durationMinutes {
            parts.append("\(minutes) мин")
        }
        return parts.joined(separator: " · ")
    }
}

#Preview {
    WorkoutsView()
        .modelContainer(for: AppSchema.models, inMemory: true)
        .formaColorScheme()
}
