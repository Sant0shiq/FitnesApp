import SwiftUI
import SwiftData

/// Список добавок с переключателем «включена» и переходом к настройкам каждой.
struct SupplementSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Supplement.position) private var supplements: [Supplement]

    var body: some View {
        List {
            Section {
                ForEach(supplements) { supplement in
                    HStack {
                        NavigationLink {
                            SupplementEditorView(supplement: supplement)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(supplement.name)
                                    .foregroundStyle(supplement.isActive ? Color.primary : Color.secondary)
                                Text(supplement.doseText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Toggle("Включена", isOn: Binding(
                            get: { supplement.isActive },
                            set: { newValue in
                                DataStore.perform(context, action: "toggle supplement", failure: "Добавка не включена и не выключена.") {
                                    supplement.isActive = newValue
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                }
            } footer: {
                Text("Выключенная добавка не показывается в списке «Сегодня» и в счётчике на главном экране. Её история сохраняется.")
            }
        }
        .midnightList()
        .navigationTitle("Настройки добавок")
    }
}

/// Настройки одной добавки.
struct SupplementEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: SupplementEditorViewModel

    init(supplement: Supplement) {
        _viewModel = State(initialValue: SupplementEditorViewModel(supplement: supplement))
    }

    var body: some View {
        Form {
            Section {
                TextField("Название", text: $viewModel.name)
                    .textInputAutocapitalization(.sentences)
            }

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
                Toggle("Включена", isOn: $viewModel.isActive)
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
                        dismiss()
                    }
                }
                .fontWeight(.semibold)
                .disabled(!viewModel.canSave)
            }
        }
    }
}
