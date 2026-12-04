import SwiftUI
import SwiftData

/// Приём с указанием дозы и времени: «Ещё один приём» или правка записи из истории.
struct IntakeEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: IntakeEditorViewModel
    @State private var confirmDelete = false

    /// Новый приём добавки.
    init(supplement: Supplement, date: Date = .now) {
        _viewModel = State(initialValue: IntakeEditorViewModel(supplement: supplement, date: date))
    }

    /// Правка записи из истории.
    init(intake: SupplementIntake) {
        _viewModel = State(initialValue: IntakeEditorViewModel(intake: intake))
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Доза")
                    Spacer()
                    TextField("5", text: $viewModel.dose)
                        .keyboardType(.numbersAndPunctuation)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 120)
                }
                Picker("Единица", selection: $viewModel.unit) {
                    ForEach(viewModel.unitOptions, id: \.self) { unit in
                        Text(unit).tag(unit)
                    }
                }
                DatePicker("Дата и время", selection: $viewModel.date, in: ...Date.now)
            } footer: {
                Text("Фактически принятая доза. Стандартная доза в настройках не меняется.")
            }

            if viewModel.isEditing {
                Section {
                    Button("Удалить запись", role: .destructive) {
                        confirmDelete = true
                    }
                }
            }
        }
        .midnightList()
        .navigationTitle(viewModel.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    if viewModel.save(in: context) {
                        dismiss()
                    }
                }
                .fontWeight(.semibold)
                .disabled(!viewModel.canSave)
            }
        }
        .confirmationDialog("Удалить запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                if viewModel.delete(in: context) {
                    dismiss()
                }
            }
        }
    }
}
