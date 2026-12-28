import SwiftUI
import SwiftData

/// Экран тренировки: упражнения, прошлый результат, подходы, таймер отдыха.
/// Открывается и для идущей тренировки, и для правки уже завершённой (тогда без таймера и кнопки «Завершить»).
struct WorkoutSessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var workout: Workout

    @State private var timer = RestTimerModel()
    /// Прошлые результаты по ключу упражнения. Загружаются один раз при открытии.
    @State private var previous: [String: PreviousResult] = [:]
    /// Питание за последние дни против поддержания.
    @State private var fuel: FuelCheck?
    @State private var confirmFinish = false
    @State private var confirmDelete = false
    /// Тренировка уже завершена или удалена и экран закрывается: её данные больше не читаем.
    @State private var isClosing = false
    /// Текст ошибки сохранения для пользователя.
    @State private var saveError: String?
    /// Упражнение, которое пользователь заменяет (открыт лист выбора).
    @State private var replacing: WorkoutExercise?
    @State private var showAddExercise = false
    @State private var showVoice = false
    @State private var confirmShorten = false
    @Query private var limitations: [TrainingLimitation]

    static func fuelIcon(_ state: FuelState) -> String {
        switch state {
        case .surplus: return "flame.fill"
        case .deficit: return "leaf"
        case .lowFuel: return "battery.25"
        case .maintenance, .unknown: return "equal.circle"
        }
    }

    var body: some View {
        if isClosing {
            Color.clear
        } else {
            content
        }
    }

    private var content: some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.dateTime(workout.date))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Выполнено подходов: \(workout.completedSetsCount)")
                            .font(.headline)
                    }
                    Spacer()
                    if workout.isFinished {
                        Label("Завершена", systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                }
            }

            if !workout.isFinished, let fuel, let summary = fuel.summary {
                Section {
                    Label(summary, systemImage: Self.fuelIcon(fuel.state))
                        .font(.subheadline)
                        .accessibilityIdentifier("training-fuel")
                } header: {
                    Text("Нагрузка и питание")
                } footer: {
                    Text(fuel.fromQuestionnaire
                         ? "Сравнение с поддержанием по анкете: \(fuel.baselineKcal) ккал."
                         : "Анкета нормы не заполнена — сравнение с целью калорий \(fuel.baselineKcal) ккал. Точнее будет после анкеты в настройках (Цели → Анкета и норма).")
                }
            }

            if !workout.isFinished, !activeLimitations.isEmpty {
                Section {
                    ForEach(activeLimitations) { limitation in
                        Label(TrainingLimits.line(limitation), systemImage: "bandage")
                            .font(.subheadline)
                    }
                } header: {
                    Text("Твои ограничения")
                } footer: {
                    Text(TrainingLimits.safetyNote)
                }
            }

            ForEach(workout.orderedExercises) { item in
                WorkoutExerciseSection(
                    item: item,
                    previous: previous[item.exerciseKey],
                    onToggle: { set in
                        perform("Отметка подхода не сохранилась. Попробуйте ещё раз.") {
                            try WorkoutService.toggleCompleted(set, in: context)
                        }
                    },
                    onAddSet: {
                        perform("Подход не добавлен: не удалось сохранить. Попробуйте ещё раз.") {
                            try WorkoutService.addSet(to: item, in: context)
                        }
                    },
                    onDeleteSet: { set in
                        perform("Подход не удалён: не удалось сохранить. Попробуйте ещё раз.") {
                            try WorkoutService.deleteSet(set, in: context)
                        }
                    },
                    onReplace: workout.isFinished ? nil : { replacing = item },
                    limitationNotes: workout.isFinished ? [] : TrainingLimits
                        .matching(activeLimitations, muscleGroup: item.muscleGroup)
                        .map(TrainingLimits.line),
                    fuel: workout.isFinished ? .unknown : (fuel?.state ?? .unknown)
                )
            }

            if !workout.isFinished {
                Section {
                    Button {
                        showAddExercise = true
                    } label: {
                        Label("Добавить упражнение", systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("add-exercise")
                } footer: {
                    Text("Добавляется только в эту тренировку. Программа A/B/C не меняется.")
                }
            }

            Section("Заметка") {
                TextField("Самочувствие, сон, что изменить", text: $workout.notes, axis: .vertical)
                    .lineLimit(2...6)
            }

            if !workout.isFinished {
                Section {
                    Button {
                        confirmFinish = true
                    } label: {
                        Label("Завершить тренировку", systemImage: "flag.checkered")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.onAccent)
                    .controlSize(.large)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    Button("Удалить эту тренировку", role: .destructive) {
                        confirmDelete = true
                    }
                }
            }
        }
        .midnightList()
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !workout.isFinished {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Завершить") { confirmFinish = true }
                        .fontWeight(.semibold)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        saveEdits(reason: "before voice sets")
                        showVoice = true
                    } label: {
                        Label("Подходы голосом", systemImage: "mic.fill")
                    }
                    .accessibilityIdentifier("voice-workout")
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        saveEdits(reason: "before shorten")
                        confirmShorten = true
                    } label: {
                        Label("Мало времени или устал", systemImage: "tortoise")
                    }
                    .disabled(WorkoutService.setsRemovedByShortening(workout) == 0)
                    .accessibilityIdentifier("shorten-workout")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { hideKeyboard() }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !workout.isFinished {
                RestTimerBar(timer: timer)
            }
        }
        .confirmationDialog("Завершить тренировку?", isPresented: $confirmFinish, titleVisibility: .visible) {
            if unfinishedWeightSets.isEmpty {
                Button("Завершить") { finish() }
            } else {
                Button("Удалить их и завершить", role: .destructive) { finish() }
                Button("Вернуться и дописать", role: .cancel) {}
            }
        } message: {
            Text(finishMessage)
        }
        .confirmationDialog("Облегчить эту тренировку?", isPresented: $confirmShorten, titleVisibility: .visible) {
            Button("Оставить по \(WorkoutService.shortSets) подхода") {
                perform("Тренировка не изменилась: не удалось сохранить. Попробуйте ещё раз.") {
                    try WorkoutService.shorten(workout, in: context)
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Уберутся пустые подходы с конца (\(WorkoutService.setsRemovedByShortening(workout))). Выполненные и заполненные останутся, программа не меняется. Если устал — можно взять вес чуть меньше прошлого.")
        }
        .confirmationDialog("Удалить тренировку?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { deleteWorkout() }
        } message: {
            Text("Все подходы этой тренировки будут удалены.")
        }
        .alert("Не удалось сохранить", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
        .sheet(item: $replacing) { item in
            ExercisePickerView(title: "Заменить «\(item.exerciseName)»", excludedKeys: usedKeys) { exercise in
                editExercises("Упражнение не заменено: не удалось сохранить. Попробуйте ещё раз.") {
                    try WorkoutService.replaceExercise(item, with: exercise, in: context)
                }
            }
        }
        .sheet(isPresented: $showVoice) {
            VoiceWorkoutView(workout: workout)
        }
        .sheet(isPresented: $showAddExercise) {
            ExercisePickerView(title: "Добавить упражнение", excludedKeys: usedKeys) { exercise in
                editExercises("Упражнение не добавлено: не удалось сохранить. Попробуйте ещё раз.") {
                    try WorkoutService.addExercise(exercise, to: workout, in: context)
                }
            }
        }
        .task {
            fuel = TrainingFuel.current(in: context)
            loadPrevious()
        }
        // Приложение уходит в фон: сохраняем введённые вес, повторения и заметку сразу,
        // не дожидаясь автосохранения SwiftData.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                saveEdits(reason: "app left foreground")
            }
        }
        .onDisappear {
            // Таймер не останавливаем: при переключении вкладки он продолжает идти.
            saveEdits(reason: "workout screen disappeared")
        }
    }

    // MARK: - Действия

    private var activeLimitations: [TrainingLimitation] {
        limitations.filter(\.isActive)
    }

    private func loadPrevious() {
        var result: [String: PreviousResult] = [:]
        for item in workout.workoutExercises {
            if let found = WorkoutHistory.previousResult(
                forKey: item.exerciseKey,
                before: workout.date,
                excluding: workout,
                in: context
            ) {
                result[item.exerciseKey] = found
            }
        }
        previous = result
    }

    /// Выполняет действие с тренировкой. Ошибку сохранения показывает пользователю
    /// (в лог она уже записана в WorkoutService).
    private func perform(_ failureMessage: String, _ action: () throws -> Void) {
        do {
            try action()
        } catch {
            saveError = failureMessage
        }
    }

    /// Ключи упражнений этой тренировки: в листе выбора они скрыты, чтобы не было дублей.
    private var usedKeys: Set<String> {
        Set(workout.workoutExercises.filter { !$0.isDeleted }.map(\.exerciseKey))
    }

    /// Добавление или замена упражнения. Понятный отказ (например, «уже записаны подходы»)
    /// показывается своим текстом, сбой сохранения — общим. После успеха обновляются подсказки «Прошлый раз».
    private func editExercises(_ failureMessage: String, _ action: () throws -> Void) {
        hideKeyboard()
        do {
            try action()
            loadPrevious()
        } catch let error as WorkoutEditError {
            saveError = error.errorDescription
        } catch {
            saveError = failureMessage
        }
    }

    private func saveEdits(reason: String) {
        guard !isClosing else { return }
        perform("Введённые данные тренировки пока не сохранились. Не закрывайте приложение и попробуйте ещё раз.") {
            try WorkoutService.save(context, reason: reason)
        }
    }

    private var unfinishedWeightSets: [WorkoutSet] {
        WorkoutService.setsWithWeightButNoReps(in: workout)
    }

    /// Если есть подходы с весом без повторений, предупреждаем: при завершении они удалятся.
    private var finishMessage: String {
        let pending = unfinishedWeightSets
        guard !pending.isEmpty else {
            return "Подходы с заполненными повторениями сохранятся как выполненные, пустые подходы удалятся."
        }
        let names = Set(pending.compactMap { $0.workoutExercise?.exerciseName }).sorted()
        return "Подходов с весом, но без повторений: \(pending.count) (\(names.joined(separator: ", "))). "
            + "При завершении они удалятся. Чтобы сохранить, впишите повторения."
    }

    /// Завершение сохраняется сразу, до закрытия экрана. Экран закрывается только после
    /// успешного сохранения и больше не показывает подходы, удалённые при завершении.
    private func finish() {
        hideKeyboard()
        do {
            try WorkoutService.finish(workout, in: context)
        } catch {
            saveError = "Тренировка не завершена: не удалось сохранить. Введённые подходы на месте, попробуйте ещё раз."
            return
        }
        close()
    }

    private func deleteWorkout() {
        hideKeyboard()
        do {
            try WorkoutService.delete(workout, in: context)
        } catch {
            saveError = "Тренировка не удалена: не удалось сохранить. Попробуйте ещё раз."
            return
        }
        close()
    }

    private func close() {
        isClosing = true
        dismiss()
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// Одно упражнение на экране тренировки.
struct WorkoutExerciseSection: View {
    let item: WorkoutExercise
    let previous: PreviousResult?
    let onToggle: (WorkoutSet) -> Void
    let onAddSet: () -> Void
    let onDeleteSet: (WorkoutSet) -> Void
    /// nil — замена недоступна (завершённая тренировка).
    var onReplace: (() -> Void)? = nil
    /// Заметки об ограничениях, которые может задеть это упражнение.
    var limitationNotes: [String] = []
    /// Питание за последние дни — влияет на совет по весу.
    var fuel: FuelState = .unknown
    @State private var setPendingDeletion: WorkoutSet?
    @State private var showDeleteConfirmation = false

    var body: some View {
        let sets = item.orderedSets

        Section {
            ForEach(limitationNotes, id: \.self) { note in
                Label("Учти: \(note)", systemImage: "exclamationmark.triangle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            if let previous {
                PreviousResultView(previous: previous, unit: item.unit, repMin: item.repMin, muscleGroup: item.muscleGroup, fuel: fuel)
            }

            SetHeaderRow()

            ForEach(sets) { set in
                SetRowView(
                    set: set,
                    unit: item.unit,
                    hint: previous?.sets.first { $0.setNumber == set.setNumber },
                    onToggle: { onToggle(set) },
                    onDelete: { requestDeletion(of: set) }
                )
                // Свайп только предлагает удалить: подход удаляется после подтверждения.
                // Не role: .destructive — иначе List сразу убирает строку до подтверждения.
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        requestDeletion(of: set)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                    .tint(.red)
                }
            }

            if let current = WorkoutService.currentSet(of: item) {
                quickEntryRow(for: current)
            }

            Button {
                onAddSet()
            } label: {
                Label("Добавить подход", systemImage: "plus.circle")
                    .font(.subheadline)
            }

            ExerciseTechniqueLink(exerciseKey: item.exerciseKey, exerciseName: item.exerciseName, muscleGroup: item.muscleGroup)

            ExerciseHistoryLink(item: item)

            if let onReplace {
                Button {
                    onReplace()
                } label: {
                    Label("Заменить упражнение", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline)
                }
                // Пока в упражнении есть записанные подходы, замена недоступна:
                // иначе результаты попали бы в историю другого упражнения.
                .disabled(WorkoutService.hasEnteredSets(item))
                .accessibilityIdentifier("replace-exercise-\(item.exerciseKey)")
            }

            if ProgressionAdvisor.reachedTop(item) {
                Label(ProgressionAdvisor.hintText, systemImage: "arrow.up.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.green)
            }
        } header: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(item.position + 1). \(item.exerciseName)")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text("Цель: \(item.targetText) · \(item.muscleGroup)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .textCase(nil)
        }
        .confirmationDialog("Удалить подход?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Удалить подход", role: .destructive) {
                if let setPendingDeletion { onDeleteSet(setPendingDeletion) }
                setPendingDeletion = nil
            }
            Button("Отмена", role: .cancel) { setPendingDeletion = nil }
        } message: {
            Text("Подход будет удалён, остальные перенумеруются.")
        }
    }

    private func requestDeletion(of set: WorkoutSet) {
        setPendingDeletion = set
        showDeleteConfirmation = true
    }

    /// Быстрый ввод текущего подхода: шаг веса и «как в прошлый раз».
    private func quickEntryRow(for current: WorkoutSet) -> some View {
        let step = WorkoutService.weightStep
        let hint = previous?.sets.first { $0.setNumber == current.setNumber }
        let minusDisabled = current.weight <= 0 && (hint?.weight ?? 0) <= 0
        return HStack(spacing: 12) {
            Text("Подход \(current.setNumber)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("−\(Fmt.compact(step))") {
                WorkoutService.adjustWeight(of: current, by: -step, fallback: hint?.weight)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.subheadline.monospacedDigit())
            .disabled(minusDisabled)
            .accessibilityIdentifier("weight-minus-\(item.exerciseKey)")
            Button("+\(Fmt.compact(step))") {
                WorkoutService.adjustWeight(of: current, by: step, fallback: hint?.weight)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.subheadline.monospacedDigit())
            .accessibilityIdentifier("weight-plus-\(item.exerciseKey)")
            if let hint {
                // Короткая подпись: на узком экране три кнопки должны уместиться в строку.
                Button("Прошлый раз") {
                    WorkoutService.fill(current, from: hint)
                }
                .accessibilityLabel("Заполнить подход как в прошлый раз")
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.subheadline.monospacedDigit())
                .accessibilityIdentifier("fill-previous-\(item.exerciseKey)")
            }
        }
    }
}

/// «Прошлый раз: 100 кг × 8 …» — только подсказка, ничего не подставляется.
struct PreviousResultView: View {
    let previous: PreviousResult
    let unit: String
    var repMin: Int = 1
    var muscleGroup: String = ""
    var fuel: FuelState = .unknown

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Прошлый раз · \(Fmt.shortDate(previous.date))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(previous.sets) { set in
                Text(Fmt.setLine(weight: set.weight, reps: set.reps, rir: set.rir, unit: unit))
                    .font(.subheadline.monospacedDigit())
            }
            if let tip = ProgressionAdvisor.tip(for: previous, repMin: repMin, muscleGroup: muscleGroup, unit: unit, fuel: fuel) {
                let up = ProgressionAdvisor.suggestsIncrease(previous, fuel: fuel)
                Label(tip, systemImage: up ? "arrow.up.circle.fill" : "arrow.right.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(up ? Color.green : Color.secondary)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Подписи колонок над подходами.
struct SetHeaderRow: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("№").frame(width: 22)
            Text("Вес").frame(width: 72)
            Text("Повт.").frame(width: 56)
            Text("RIR").frame(width: 48)
            Spacer()
            Text("Готово")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// Строка подхода: вес, повторения, RIR, отметка «выполнен».
/// Серым в пустых полях показан результат прошлой тренировки (только подсказка).
struct SetRowView: View {
    let set: WorkoutSet
    let unit: String
    let hint: SetSnapshot?
    let onToggle: () -> Void
    let onDelete: () -> Void

    @State private var weightText: String
    @State private var repsText: String
    @State private var rirText: String

    init(set: WorkoutSet, unit: String, hint: SetSnapshot?, onToggle: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.set = set
        self.unit = unit
        self.hint = hint
        self.onToggle = onToggle
        self.onDelete = onDelete
        _weightText = State(initialValue: set.weight > 0 ? Fmt.compact(set.weight) : "")
        _repsText = State(initialValue: set.reps > 0 ? String(set.reps) : "")
        _rirText = State(initialValue: set.rir.map { String($0) } ?? "")
    }

    var body: some View {
        HStack(spacing: 8) {
            Text("\(set.setNumber)")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22)

            numberField(
                text: $weightText,
                placeholder: hint.map { $0.weight > 0 ? Fmt.compact($0.weight) : "0" } ?? unit,
                keyboard: .decimalPad,
                width: 72
            )
            numberField(
                text: $repsText,
                placeholder: hint.map { String($0.reps) } ?? "0",
                keyboard: .numberPad,
                width: 56
            )
            numberField(
                text: $rirText,
                placeholder: hint?.rir.map { String($0) } ?? "–",
                keyboard: .numberPad,
                width: 48
            )

            Spacer(minLength: 0)

            Button(action: onToggle) {
                Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(set.isCompleted ? Theme.positive : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(set.isCompleted ? "Подход выполнен" : "Отметить подход выполненным")

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Удалить подход \(set.setNumber)")
        }
        .onChange(of: weightText) { _, newValue in
            set.weight = max(NumberParser.parse(newValue) ?? 0, 0)
        }
        .onChange(of: repsText) { _, newValue in
            set.reps = max(Int(newValue.trimmingCharacters(in: .whitespaces)) ?? 0, 0)
        }
        .onChange(of: rirText) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespaces)
            set.rir = trimmed.isEmpty ? nil : Int(trimmed).map { max($0, 0) }
        }
        // Если вес подставлен приложением (из предыдущего подхода), обновляем поле.
        .onChange(of: set.weight) { _, newValue in
            let shown = NumberParser.parse(weightText) ?? 0
            if shown != newValue {
                weightText = newValue > 0 ? Fmt.compact(newValue) : ""
            }
        }
        .onChange(of: set.reps) { _, newValue in
            let shown = Int(repsText.trimmingCharacters(in: .whitespaces)) ?? 0
            if shown != newValue {
                repsText = newValue > 0 ? String(newValue) : ""
            }
        }
    }

    private func numberField(text: Binding<String>, placeholder: String, keyboard: UIKeyboardType, width: CGFloat) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.body.monospacedDigit())
            .padding(.vertical, 6)
            .frame(width: width)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
