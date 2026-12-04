import SwiftUI
import SwiftData

/// Форма добавления и редактирования замера талии.
/// Если за выбранный день уже есть замер, спрашивает, заменить ли его значение,
/// вместо того чтобы создавать вторую запись.
struct WaistEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: WaistEditorViewModel
    @State private var confirmDelete = false
    @State private var sameDayEntry: WaistEntry?
    @State private var confirmReplace = false
    @FocusState private var fieldFocused: Bool

    /// - entry: запись для редактирования (nil — новая запись)
    /// - lastValue: последний замер, подставляется в поле
    init(entry: WaistEntry? = nil, lastValue: Double? = nil) {
        _viewModel = State(initialValue: WaistEditorViewModel(entry: entry, lastValue: lastValue))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 16) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("0,0", text: $viewModel.centimetersText)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .focused($fieldFocused)
                                .frame(maxWidth: 220)
                            Text("см")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)

                        HStack(spacing: 10) {
                            adjustButton("−1", delta: -1)
                            adjustButton("−0,5", delta: -0.5)
                            adjustButton("+0,5", delta: 0.5)
                            adjustButton("+1", delta: 1)
                        }
                    }
                    .padding(.vertical, 8)
                } footer: {
                    if viewModel.showsError {
                        Text("Введите значение от \(Int(WaistEditorViewModel.minValue)) до \(Int(WaistEditorViewModel.maxValue)) см")
                            .foregroundStyle(.red)
                    } else {
                        Text("Меряй утром, до еды, на уровне пупка, на спокойном выдохе. Лента без натяжения.")
                    }
                }

                Section {
                    DatePicker("Дата", selection: $viewModel.date, in: ...Date.now, displayedComponents: .date)
                    TextField("Заметка (необязательно)", text: $viewModel.note)
                } footer: {
                    Text("Один замер в день. Если за этот день уже есть замер, его можно будет заменить.")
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
            .navigationTitle(viewModel.isEditing ? "Изменить замер" : "Новый замер")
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
                "За этот день уже есть замер",
                isPresented: $confirmReplace,
                titleVisibility: .visible,
                presenting: sameDayEntry
            ) { existing in
                Button("Заменить на \(Fmt.cm(viewModel.parsedValue))") {
                    if viewModel.save(in: context, replacing: existing) {
                        dismiss()
                    }
                }
                Button("Отмена", role: .cancel) {}
            } message: { existing in
                Text("\(Fmt.shortDate(existing.date)): \(Fmt.cm(existing.centimeters)). Заменить значение? Второй записи за день не будет.")
            }
            .onAppear {
                if !viewModel.isEditing {
                    fieldFocused = true
                }
            }
        }
    }

    /// Сохраняет сразу или сначала спрашивает про замену замера за тот же день.
    private func trySave() {
        if let existing = viewModel.sameDayEntry(in: context) {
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
    WaistEditorView(lastValue: 112)
        .modelContainer(for: AppSchema.models, inMemory: true)
}
