import SwiftUI
import SwiftData

/// Конструктор своей программы: название, упражнения, подходы и повторы, порядок.
/// Каждое изменение сохраняется сразу. Удаление программы не трогает прошлые тренировки.
struct PlanEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let plan: WorkoutPlan

    @State private var title: String
    @State private var focus: String
    @State private var showPicker = false
    @State private var confirmDelete = false
    @State private var errorText: String?

    init(plan: WorkoutPlan) {
        self.plan = plan
        _title = State(initialValue: plan.title)
        _focus = State(initialValue: plan.focus)
    }

    var body: some View {
        Form {
            Section("Программа") {
                TextField("Название", text: $title)
                    .onSubmit(saveTitle)
                    .accessibilityIdentifier("plan-title")
                TextField("Фокус, например «Спина · бицепс»", text: $focus)
                    .onSubmit(saveTitle)
            }

            Section {
                if plan.orderedExercises.isEmpty {
                    Text("Добавь упражнения из справочника или создай своё.")
                        .foregroundStyle(.secondary)
                }
                ForEach(plan.orderedExercises) { item in
                    PlanExerciseRow(item: item, name: exerciseName(item.exerciseKey)) { sets, low, high in
                        run { try WorkoutPlanService.setTarget(item, sets: sets, repMin: low, repMax: high, in: context) }
                    }
                }
                .onMove { source, destination in
                    run { try WorkoutPlanService.move(in: plan, from: source, to: destination, in: context) }
                }
                .onDelete { offsets in
                    let items = offsets.map { plan.orderedExercises[$0] }
                    run {
                        for item in items {
                            try WorkoutPlanService.removeExercise(item, in: context)
                        }
                    }
                }

                Button {
                    showPicker = true
                } label: {
                    Label("Добавить упражнение", systemImage: "plus.circle.fill")
                }
                .accessibilityIdentifier("plan-add-exercise")
            } header: {
                Text("Упражнения")
            } footer: {
                if !plan.orderedExercises.isEmpty {
                    Text("Порядок меняется кнопкой «Изменить». Смахни упражнение влево, чтобы убрать его из программы.")
                }
            }

            if let errorText {
                Section {
                    Label(errorText, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button("Удалить программу", role: .destructive) {
                    confirmDelete = true
                }
            } footer: {
                Text("Прошлые тренировки по этой программе останутся в истории.")
            }
        }
        .midnightList()
        .navigationTitle(plan.title.isEmpty ? "Программа" : plan.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !plan.orderedExercises.isEmpty {
                EditButton()
            }
        }
        .onDisappear(perform: saveTitle)
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(
                title: "Добавить в программу",
                excludedKeys: Set(plan.orderedExercises.map(\.exerciseKey))
            ) { exercise in
                run { try WorkoutPlanService.addExercise(exercise, to: plan, in: context) }
            }
        }
        .confirmationDialog("Удалить программу «\(plan.title)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                deletePlan()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Удалится только программа. Тренировки по ней останутся в истории.")
        }
    }

    private func saveTitle() {
        guard !plan.isDeleted, title != plan.title || focus != plan.focus else { return }
        run { try WorkoutPlanService.rename(plan, title: title, focus: focus, in: context) }
        if errorText != nil { title = plan.title }
    }

    /// Сначала закрываем экран, потом удаляем: иначе экран успел бы обратиться к уже удалённой записи.
    private func deletePlan() {
        let target = plan
        let context = context
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !target.isDeleted else { return }
            do {
                try WorkoutPlanService.delete(target, in: context)
            } catch {
                SaveErrorPresenter.report("Программа не удалена. Попробуйте ещё раз.")
            }
        }
    }

    private func run(_ action: () throws -> Void) {
        do {
            try action()
            errorText = nil
        } catch let error as WorkoutPlanError {
            errorText = error.errorDescription
        } catch {
            errorText = "Изменение не сохранено. Попробуйте ещё раз."
        }
    }

    private func exerciseName(_ key: String) -> String {
        WorkoutService.exercise(forKey: key, in: context)?.name ?? WorkoutPrograms.defaultName(forKey: key)
    }
}

/// Строка упражнения программы: подходы и диапазон повторов.
private struct PlanExerciseRow: View {
    let item: WorkoutPlanExercise
    let name: String
    let onChange: (_ sets: Int, _ repMin: Int, _ repMax: Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name)
                .font(.body.weight(.semibold))
            Stepper(value: Binding(
                get: { item.sets },
                set: { onChange($0, item.repMin, item.repMax) }
            ), in: WorkoutPlanService.setsRange) {
                Text("Подходов: \(item.sets)")
                    .font(.subheadline.monospacedDigit())
            }
            Stepper(value: Binding(
                get: { item.repMin },
                set: { onChange(item.sets, $0, max($0, item.repMax)) }
            ), in: WorkoutPlanService.repsRange) {
                Text("Повторов от: \(item.repMin)")
                    .font(.subheadline.monospacedDigit())
            }
            Stepper(value: Binding(
                get: { item.repMax },
                set: { onChange(item.sets, item.repMin, $0) }
            ), in: item.repMin...WorkoutPlanService.repsRange.upperBound) {
                Text("до: \(item.repMax)")
                    .font(.subheadline.monospacedDigit())
            }
        }
        .padding(.vertical, 4)
    }
}
