import SwiftUI
import SwiftData

/// «Выбрать добавки»: пользователь сам собирает свой список из справочника или добавляет свою.
/// Сверху — подсказки под цель из анкеты. Убрать добавку из своих = выключить её:
/// настройки и история приёма сохраняются.
struct SupplementCatalogView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Supplement.position) private var supplements: [Supplement]
    @Query private var settings: [UserSettings]
    @State private var search = ""
    @State private var editing: Supplement?
    @State private var addingCustom = false

    private var goal: BodyGoal? { BodyGoal(rawValue: settings.first?.goalRaw ?? "") }

    private var filtered: [Supplement] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return supplements }
        return supplements.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        let suggestions = search.isEmpty ? SupplementCatalog.suggestions(for: goal, supplements: supplements) : []
        let mineCount = supplements.filter(\.isActive).count

        List {
            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions) { item in
                        SupplementSuggestionRow(supplement: item.supplement, reason: item.reason) {
                            SupplementService.setActive(item.supplement, true, in: context)
                        }
                    }
                } header: {
                    Text(goal.map { "Может пригодиться: \($0.title.lowercased())" } ?? "Может пригодиться")
                } footer: {
                    Text(goal == nil
                         ? "Укажи цель в анкете нормы КБЖУ, и подсказки станут точнее. \(SupplementCatalog.disclaimer)"
                         : SupplementCatalog.disclaimer)
                }
            }

            Section {
                Button {
                    addingCustom = true
                } label: {
                    Label("Своя добавка", systemImage: "plus.circle")
                }
            } footer: {
                Text("В моих: \(mineCount). Нажми на добавку, чтобы добавить её в свой список или убрать. Смахни влево, чтобы изменить дозу и время.")
            }

            ForEach(SupplementCatalog.Category.allCases) { category in
                let items = filtered.filter { SupplementCatalog.category(forKey: $0.key) == category }
                if !items.isEmpty {
                    Section(category.title) {
                        ForEach(items) { supplement in
                            catalogRow(supplement)
                        }
                    }
                }
            }
        }
        .midnightList()
        .searchable(text: $search, prompt: "Найти добавку")
        .navigationTitle("Выбрать добавки")
        .navigationDestination(item: $editing) { supplement in
            SupplementEditorView(supplement: supplement)
        }
        .sheet(isPresented: $addingCustom) {
            NavigationStack {
                CustomSupplementView()
            }
        }
    }

    private func catalogRow(_ supplement: Supplement) -> some View {
        Button {
            SupplementService.setActive(supplement, !supplement.isActive, in: context)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: supplement.isActive ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(supplement.isActive ? Theme.accent : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(supplement.name)
                        .foregroundStyle(Color.primary)
                    Text([supplement.doseText, supplement.note].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(supplement.name)
        .accessibilityValue(supplement.isActive ? "в моих добавках" : "не выбрана")
        .swipeActions(edge: .trailing) {
            Button("Настроить", systemImage: "slider.horizontal.3") { editing = supplement }
                .tint(.indigo)
        }
    }
}

/// Подсказка под цель: название, зачем, кнопка «Добавить».
struct SupplementSuggestionRow: View {
    let supplement: Supplement
    let reason: String
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(supplement.name)
                    .font(.body.weight(.semibold))
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("Добавить", systemImage: "plus") { onAdd() }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .accessibilityLabel("Добавить \(supplement.name)")
        }
        .padding(.vertical, 2)
    }
}

/// Своя добавка, которой нет в справочнике.
struct CustomSupplementView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var dose = ""
    @State private var unit = "г"
    @State private var isDaily = false
    @State private var timeOfDay = ""
    @State private var note = ""
    @State private var found: SupplementBarcode.Result?
    @State private var saveAsFood = true

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !dose.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextField("Название, например «Омега-3 Now Foods»", text: $name)
                    .textInputAutocapitalization(.sentences)
            }
            SupplementBarcodeSection(
                name: $name, note: $note, dose: dose, unit: unit, found: $found, saveAsFood: $saveAsFood
            )
            Section {
                HStack {
                    Text("Доза")
                    Spacer()
                    TextField("1", text: $dose)
                        .keyboardType(.numbersAndPunctuation)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 120)
                }
                Picker("Единица", selection: $unit) {
                    ForEach(SupplementService.units, id: \.self) { Text($0).tag($0) }
                }
            } header: {
                Text("Стандартная доза")
            } footer: {
                Text("Подставляется при нажатии «Принял». Можно указать диапазон, например «6–8».")
            }
            Section {
                Toggle("Ежедневная", isOn: $isDaily)
                TextField("Когда принимаю (необязательно)", text: $timeOfDay)
                TextField("Заметка", text: $note, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .midnightList()
        .navigationTitle("Своя добавка")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Добавить") {
                    if SupplementService.addCustom(
                        name: name, dose: dose, unit: unit, isDaily: isDaily,
                        timeOfDay: timeOfDay, note: note, in: context
                    ) != nil {
                        if let found, saveAsFood, !found.isLocal {
                            SupplementBarcode.saveAsFood(found, in: context)
                        }
                        dismiss()
                    }
                }
                .fontWeight(.semibold)
                .disabled(!canSave)
            }
        }
    }
}
