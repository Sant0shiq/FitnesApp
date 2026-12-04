import SwiftUI
import SwiftData

/// Выбор упражнения из справочника или создание своего.
/// Сам ничего не меняет в тренировке: выбранное упражнение отдаётся в `onPick`.
struct ExercisePickerView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    /// Ключи упражнений, которые уже есть в тренировке: их выбрать нельзя.
    let excludedKeys: Set<String>
    let onPick: (Exercise) -> Void

    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var showNewExercise = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showNewExercise = true
                    } label: {
                        Label("Новое упражнение", systemImage: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("new-exercise")
                }

                if grouped.isEmpty {
                    Section {
                        Text(search.isEmpty ? "Все упражнения справочника уже в тренировке." : "Ничего не найдено.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(grouped, id: \.group) { entry in
                    Section(entry.group) {
                        ForEach(entry.items) { exercise in
                            Button {
                                pick(exercise)
                            } label: {
                                HStack {
                                    Text(exercise.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if exercise.key.hasPrefix(WorkoutService.customKeyPrefix) {
                                        Text("своё")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .midnightList()
            .searchable(text: $search, prompt: "Поиск упражнения")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
            .sheet(isPresented: $showNewExercise) {
                NewExerciseView(initialName: search) { exercise in
                    pick(exercise)
                }
            }
        }
    }

    /// Закрытие этого листа закрывает и форму нового упражнения, если она открыта поверх.
    private func pick(_ exercise: Exercise) {
        onPick(exercise)
        dismiss()
    }

    /// Доступные упражнения по группам мышц, с учётом поиска.
    private var grouped: [ExerciseGroup] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let available = exercises.filter { exercise in
            guard !excludedKeys.contains(exercise.key) else { return false }
            return query.isEmpty || exercise.name.localizedCaseInsensitiveContains(query)
        }
        let byGroup = Dictionary(grouping: available) { $0.muscleGroup.isEmpty ? "Другое" : $0.muscleGroup }
        return byGroup.keys.sorted().map { ExerciseGroup(group: $0, items: byGroup[$0] ?? []) }
    }
}

private struct ExerciseGroup {
    let group: String
    let items: [Exercise]
}

/// Форма своего упражнения: название и группа мышц.
struct NewExerciseView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let onCreate: (Exercise) -> Void

    @State private var name: String
    @State private var muscleGroup = WorkoutService.muscleGroups[0]
    @State private var errorText: String?

    init(initialName: String = "", onCreate: @escaping (Exercise) -> Void) {
        self.onCreate = onCreate
        _name = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Название") {
                    TextField("Например, Жим в хаммере", text: $name)
                        .accessibilityIdentifier("new-exercise-name")
                }
                Section("Группа мышц") {
                    Picker("Группа мышц", selection: $muscleGroup) {
                        ForEach(WorkoutService.muscleGroups, id: \.self) { group in
                            Text(group).tag(group)
                        }
                    }
                    .pickerStyle(.menu)
                }
                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .midnightList()
            .navigationTitle("Новое упражнение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func create() {
        do {
            let exercise = try WorkoutService.createExercise(name: name, muscleGroup: muscleGroup, in: context)
            onCreate(exercise)
        } catch let error as WorkoutEditError {
            errorText = error.errorDescription
        } catch {
            errorText = "Упражнение не сохранено. Попробуйте ещё раз."
        }
    }
}
