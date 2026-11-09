import SwiftUI
import SwiftData

/// Форма добавления и редактирования веса.
/// Открывается одним нажатием с главного экрана; прошлый вес подставлен заранее,
/// дата и время — текущие.
struct WeightEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: WeightEditorViewModel
    @State private var confirmDelete = false
    @FocusState private var fieldFocused: Bool

    /// - entry: запись для редактирования (nil — новая запись)
    /// - lastWeight: последний известный вес, подставляется в поле
    init(entry: WeightEntry? = nil, lastWeight: Double? = nil) {
        _viewModel = State(initialValue: WeightEditorViewModel(entry: entry, lastWeight: lastWeight))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 16) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("0,0", text: $viewModel.weightText)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .focused($fieldFocused)
                                .frame(maxWidth: 220)
                            Text("кг")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)

                        HStack(spacing: 10) {
                            adjustButton("−0,5", delta: -0.5)
                            adjustButton("−0,1", delta: -0.1)
                            adjustButton("+0,1", delta: 0.1)
                            adjustButton("+0,5", delta: 0.5)
                        }
                    }
                    .padding(.vertical, 8)
                } footer: {
                    if viewModel.showsError {
                        Text("Введите вес от \(Int(WeightEditorViewModel.minWeight)) до \(Int(WeightEditorViewModel.maxWeight)) кг")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    DatePicker("Дата и время", selection: $viewModel.date)
                    TextField("Заметка (необязательно)", text: $viewModel.note)
                }

                if viewModel.isEditing {
                    Section {
                        Button("Удалить запись", role: .destructive) {
                            confirmDelete = true
                        }
                    }
                }
            }
            .navigationTitle(viewModel.isEditing ? "Изменить вес" : "Новый вес")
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
            .confirmationDialog("Удалить эту запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if viewModel.delete(in: context) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                // Для новой записи сразу открываем клавиатуру.
                if !viewModel.isEditing {
                    fieldFocused = true
                }
            }
        }
    }

    private func adjustButton(_ title: String, delta: Double) -> some View {
        Button(title) {
            viewModel.adjust(by: delta)
        }
        .buttonStyle(.bordered)
        .font(.subheadline.monospacedDigit().weight(.semibold))
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    WeightEditorView(lastWeight: 110.2)
        .modelContainer(for: AppSchema.models, inMemory: true)
}
