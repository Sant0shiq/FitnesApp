import SwiftUI
import SwiftData

/// Настройки одной добавки.
struct SupplementEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: SupplementEditorViewModel
    @State private var found: SupplementBarcode.Result?
    @State private var saveAsFood = true

    init(supplement: Supplement) {
        _viewModel = State(initialValue: SupplementEditorViewModel(supplement: supplement))
    }

    var body: some View {
        Form {
            Section {
                TextField("Название", text: $viewModel.name)
                    .textInputAutocapitalization(.sentences)
            }

            SupplementBarcodeSection(
                name: $viewModel.name, note: $viewModel.note,
                dose: viewModel.dose, unit: viewModel.unit,
                found: $found, saveAsFood: $saveAsFood
            )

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
            } header: {
                Text("Стандартная доза")
            } footer: {
                Text("Подставляется при нажатии «Принял». Можно указать диапазон, например «6–8». Прошлые записи не меняются.")
            }

            Section {
                Toggle("В моих добавках", isOn: $viewModel.isActive)
                Toggle("Ежедневная", isOn: $viewModel.isDaily)
                TextField("Когда принимаю (необязательно)", text: $viewModel.timeOfDay)
                TextField("Заметка", text: $viewModel.note, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .midnightList()
        .navigationTitle(viewModel.supplement.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    if viewModel.save(in: context) {
                        if let found, saveAsFood, !found.isLocal {
                            SupplementBarcode.saveAsFood(found, in: context)
                        }
                        dismiss()
                    }
                }
                .fontWeight(.semibold)
                .disabled(!viewModel.canSave)
            }
        }
    }
}
