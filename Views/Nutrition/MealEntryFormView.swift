import SwiftUI
import SwiftData

/// Ручной ввод еды (название, граммы, калории, БЖУ) и редактирование записи дневника.
struct MealEntryFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: MealEntryFormViewModel
    @State private var confirmDelete = false

    /// Что сделать после сохранения. nil — просто закрыть этот экран.
    private let onSaved: (() -> Void)?

    /// Новая запись вручную.
    init(day: Date, mealType: MealType, name: String = "", onSaved: @escaping () -> Void) {
        _viewModel = State(initialValue: MealEntryFormViewModel(day: day, mealType: mealType, name: name))
        self.onSaved = onSaved
    }

    /// Новая запись с заполненными значениями на 100 г (оценка AI).
    init(day: Date, mealType: MealType, name: String, grams: Double, per100g: NutritionValues, onSaved: @escaping () -> Void) {
        _viewModel = State(initialValue: MealEntryFormViewModel(
            day: day, mealType: mealType, name: name, grams: grams, per100g: per100g))
        self.onSaved = onSaved
    }

    /// Редактирование записи.
    init(entry: MealEntry) {
        _viewModel = State(initialValue: MealEntryFormViewModel(entry: entry))
        self.onSaved = nil
    }

    var body: some View {
        Form {
            Section {
                TextField("Название, например «Шаурма»", text: $viewModel.name)
                    .textInputAutocapitalization(.sentences)
                HStack {
                    Text("Количество")
                    Spacer()
                    TextField("0", text: $viewModel.gramsText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 100)
                    Text("г")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("Значения указаны", selection: $viewModel.basis) {
                    ForEach(MealEntryFormViewModel.ValuesBasis.allCases) { basis in
                        Text(basis.title).tag(basis)
                    }
                }
                .pickerStyle(.segmented)

                numberField("Калории", unit: "ккал", text: $viewModel.kcalText)
                numberField("Белки", unit: "г", text: $viewModel.proteinText)
                numberField("Жиры", unit: "г", text: $viewModel.fatText)
                numberField("Углеводы", unit: "г", text: $viewModel.carbsText)
            } header: {
                Text("Калории и БЖУ")
            } footer: {
                Text(viewModel.basis == .per100g
                     ? "Как на упаковке: значения на 100 г. При изменении граммов итог пересчитается сам."
                     : "Сколько всего в этой порции.")
            }

            Section("Итого в дневник") {
                if let totals = viewModel.totals {
                    NutritionValuesGrid(values: totals)
                        .padding(.vertical, 4)
                } else {
                    Text(viewModel.missingHint ?? "Заполни поля выше")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("Приём пищи", selection: $viewModel.mealType) {
                    ForEach(MealType.allCases) { type in
                        Text(type.title).tag(type)
                    }
                }
            }

            if viewModel.isEditing {
                Section {
                    Button("Удалить запись", role: .destructive) {
                        confirmDelete = true
                    }
                }
            } else {
                Section {
                    Toggle("Сохранить в «Мои продукты»", isOn: $viewModel.saveToBase)
                } footer: {
                    Text("В следующий раз продукт можно будет выбрать из списка и ввести только граммы.")
                }
            }
        }
        .midnightList()
        .navigationTitle(viewModel.isEditing ? "Изменить запись" : "Ввести вручную")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.isEditing {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") { save() }
                    .fontWeight(.semibold)
                    .disabled(!viewModel.canSave)
            }
        }
        .onChange(of: viewModel.basis) { oldValue, newValue in
            viewModel.convert(from: oldValue, to: newValue)
        }
        .confirmationDialog("Удалить эту запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                if viewModel.delete(in: context) {
                    dismiss()
                }
            }
        }
    }

    private func numberField(_ title: String, unit: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 100)
            Text(unit)
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .leading)
        }
    }

    private func save() {
        guard viewModel.save(in: context) else { return }
        if let onSaved {
            onSaved()
        } else {
            dismiss()
        }
    }
}

#Preview {
    NavigationStack {
        MealEntryFormView(day: .now, mealType: .lunch, onSaved: {})
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
