import SwiftData
import SwiftUI

/// «Собрать программу под меня»: дни в неделю, цель, опыт → предложенный сплит.
/// Сохраняется только после подтверждения, как свои программы.
struct ProgramBuilderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var settings: [UserSettings]
    @Query private var limitations: [TrainingLimitation]
    @Query private var exercises: [Exercise]

    @State private var days = 3
    @State private var goal: BodyGoal = .gain
    @State private var experience: TrainingExperience = .beginner
    @State private var useLimitations = true
    @State private var confirmSave = false
    @State private var saveError: String?
    @State private var didLoadGoal = false

    private var activeAreas: [LimitationArea] {
        Array(Set(limitations.filter(\.isActive).map(TrainingLimits.area(of:))))
    }

    private var program: BuiltProgram {
        ProgramBuilder.build(days: days, goal: goal, experience: experience,
                             limitations: useLimitations ? activeAreas : [])
    }

    private func name(_ key: String) -> String {
        exercises.first { $0.key == key }?.name
            ?? WorkoutPrograms.catalog.first { $0.key == key }?.name
            ?? key
    }

    var body: some View {
        let program = program
        NavigationStack {
            List {
                Section {
                    Stepper("Дней в неделю: \(days)", value: $days, in: ProgramBuilder.daysRange)
                        .accessibilityIdentifier("builder-days")
                    Picker("Цель", selection: $goal) {
                        ForEach(BodyGoal.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Опыт в зале", selection: $experience) {
                        ForEach(TrainingExperience.allCases) { Text($0.title).tag($0) }
                    }
                    if !activeAreas.isEmpty {
                        Toggle("Учесть мои ограничения", isOn: $useLimitations)
                    }
                } header: {
                    Text("О тебе")
                }

                Section {
                    LabeledContent("Сплит", value: program.split)
                    LabeledContent("Расписание", value: program.schedule)
                    ForEach(program.notes, id: \.self) { note in
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Программа")
                }

                ForEach(Array(program.workouts.enumerated()), id: \.offset) { _, workout in
                    Section {
                        ForEach(workout.exercises, id: \.key) { item in
                            HStack {
                                Text(name(item.key))
                                Spacer()
                                Text("\(item.sets) × \(item.repMin)–\(item.repMax)")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("\(workout.title) · \(workout.focus)")
                    }
                }

                Section {
                    Button {
                        confirmSave = true
                    } label: {
                        Label("Добавить в «Мои программы»", systemImage: "plus.circle.fill")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityIdentifier("builder-save")
                } footer: {
                    Text("Старые программы и тренировки не меняются. Упражнения и подходы потом можно поправить в каждой программе.")
                }
            }
            .midnightList()
            .navigationTitle("Программа под меня")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
            .confirmationDialog("Добавить \(program.workouts.count) программ(ы) в «Мои программы»?",
                                isPresented: $confirmSave, titleVisibility: .visible) {
                Button("Добавить") { save(program) }
                Button("Отмена", role: .cancel) {}
            }
            .alert("Не сохранилось", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
            .onAppear {
                guard !didLoadGoal else { return }
                didLoadGoal = true
                if let saved = BodyGoal(rawValue: settings.first?.goalRaw ?? "") { goal = saved }
            }
        }
    }

    private func save(_ program: BuiltProgram) {
        do {
            try ProgramBuilder.save(program, in: context)
            dismiss()
        } catch {
            saveError = "Программа не добавлена: не удалось сохранить. Попробуй ещё раз."
        }
    }
}
