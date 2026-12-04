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
    /// Запись за тот же день, о замене которой спрашиваем.
    @State private var sameDayEntry: WeightEntry?
    @State private var confirmReplace = false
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
            .midnightList()
            .navigationTitle(viewModel.isEditing ? "Изменить вес" : "Новый вес")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        trySave()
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
            .confirmationDialog(
                "За этот день уже есть вес",
                isPresented: $confirmReplace,
                titleVisibility: .visible,
                presenting: sameDayEntry
            ) { existing in
                Button("Заменить на \(Fmt.kg(viewModel.parsedWeight))") {
                    if viewModel.save(in: context, replacing: existing) {
                        dismiss()
                    }
                }
                Button("Отмена", role: .cancel) {}
            } message: { existing in
                Text("\(Fmt.shortDate(existing.date)): \(Fmt.kg(existing.weight)). Заменить значение? Второй записи за день не будет.")
            }
            .onAppear {
                // Для новой записи сразу открываем клавиатуру.
                if !viewModel.isEditing {
                    fieldFocused = true
                }
            }
        }
    }

    /// Сохраняет сразу или сначала спрашивает про замену веса за тот же день.
    private func trySave() {
        let existing: WeightEntry?
        do {
            existing = try viewModel.sameDayEntry(in: context)
        } catch {
            // Не удалось проверить день — не сохраняем, чтобы не создать дубль.
            DataStore.logger.error("Weight same-day check failed: \(String(describing: error), privacy: .public)")
            SaveErrorPresenter.report("Не удалось проверить записи за этот день. Вес не сохранён, попробуйте ещё раз.")
            return
        }
        if let existing {
            fieldFocused = false
            sameDayEntry = existing
            confirmReplace = true
        } else if viewModel.save(in: context) {
            dismiss()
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
