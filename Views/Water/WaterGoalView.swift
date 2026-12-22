import SwiftUI
import SwiftData

/// Изменение цели по воде на день.
struct WaterGoalView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var goal: Int

    init(currentGoal: Int) {
        _goal = State(initialValue: currentGoal)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $goal, in: WaterService.goalRange, step: WaterService.goalStep) {
                        Text("\(Fmt.int(goal)) мл")
                            .font(.title2.weight(.bold).monospacedDigit())
                    }
                } footer: {
                    Text("По умолчанию 3 000 мл. Шаг 250 мл. Цель одна для всех дней, в том числе для истории.")
                }

                Section {
                    Button("Вернуть 3 000 мл") {
                        goal = 3000
                    }
                    .disabled(goal == 3000)
                }
            }
            .midnightList()
            .navigationTitle("Цель по воде")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        if WaterService.setGoal(goal, in: context) {
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    WaterGoalView(currentGoal: 3000)
        .modelContainer(for: AppSchema.models, inMemory: true)
}
