import SwiftUI
import SwiftData

/// «Покупки»: список на неделю из «Моего меню» и запасы «Дома есть».
struct ShoppingView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case buy = "Купить"
        case pantry = "Дома есть"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Query(sort: \ShoppingItem.name) private var items: [ShoppingItem]
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @Query(sort: \Food.name) private var foods: [Food]

    @State private var tab: Tab = .buy
    @State private var showPlan = false
    @State private var editor: AmountEditorRequest?
    @State private var confirmClear = false
    @AppStorage(PantryConsumption.enabledKey) private var autoConsume = true

    private var toBuy: [ShoppingItem] { items.filter { !$0.isBought } }
    private var bought: [ShoppingItem] { items.filter(\.isBought) }

    private var piecesByName: [String: Double] {
        var result: [String: Double] = RecipeShopping.pieceGrams
        for food in foods {
            if let piece = food.gramsPerPiece, piece > 0 { result[ShoppingPlanner.key(food.name)] = piece }
        }
        return result
    }

    var body: some View {
        List {
            Section {
                Picker("Раздел", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            switch tab {
            case .buy: buySections
            case .pantry: pantrySections
            }
        }
        .midnightList()
        .navigationTitle("Покупки")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editor = AmountEditorRequest(kind: tab == .buy ? .shopping : .pantry)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(tab == .buy ? "Добавить в покупки" : "Добавить в «Дома есть»")
            }
        }
        .sheet(isPresented: $showPlan) {
            WeekMenuPlanView()
        }
        .sheet(item: $editor) { request in
            AmountEditorView(request: request)
        }
        .confirmationDialog("Убрать купленное из списка?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Убрать купленное", role: .destructive) {
                perform("Список не изменён.") { try ShoppingPlanner.clearBought(in: context) }
            }
        } message: {
            Text("Запасы в «Дома есть» останутся.")
        }
    }

    // MARK: - Купить

    @ViewBuilder
    private var buySections: some View {
        Section {
            NavigationLink {
                WeeklyMenuView()
            } label: {
                Label("Готовое меню на неделю", systemImage: "fork.knife")
            }
            .accessibilityIdentifier("shopping-weekly-menu")
            Button {
                showPlan = true
            } label: {
                Label("Из своих блюд («Моё меню»)", systemImage: "wand.and.stars")
            }
            .accessibilityIdentifier("shopping-plan")
        } footer: {
            Text("Готовое меню подберёт блюда под цель на 7 дней. Потом отметите, что есть дома, и получите список покупок.")
        }

        Section(toBuy.isEmpty ? "Купить" : "Купить · \(toBuy.count)") {
            if toBuy.isEmpty {
                Text("Список пуст.").foregroundStyle(.secondary)
            }
            ForEach(toBuy) { item in row(item) }
                .onDelete { offsets in delete(offsets.map { toBuy[$0] }) }
        }

        if !bought.isEmpty {
            Section {
                ForEach(bought) { item in row(item) }
                Button("Убрать купленное", role: .destructive) { confirmClear = true }
            } header: {
                Text("Куплено")
            } footer: {
                Text("Купленное уже добавлено в «Дома есть».")
            }
        }
    }

    private func row(_ item: ShoppingItem) -> some View {
        Button {
            perform("Отметка не сохранена.") {
                try ShoppingPlanner.setBought(item, !item.isBought, in: context)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.isBought ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isBought ? Theme.positive : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .strikethrough(item.isBought)
                        .foregroundStyle(item.isBought ? .secondary : .primary)
                    Text(ShoppingPlanner.amountText(grams: item.grams, gramsPerPiece: piecesByName[ShoppingPlanner.key(item.name)]))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !item.fromMenu {
                    Text("вручную").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Дома есть

    @ViewBuilder
    private var pantrySections: some View {
        Section {
            if pantry.isEmpty {
                Text("Добавьте продукты, которые уже есть дома, — их не будет в закупе.")
                    .foregroundStyle(.secondary)
            }
            ForEach(pantry) { item in
                Button {
                    editor = AmountEditorRequest(kind: .pantry, name: item.name, grams: item.grams)
                } label: {
                    HStack {
                        Text(item.name)
                        Spacer()
                        if item.grams > 0 {
                            Text(ShoppingPlanner.amountText(grams: item.grams, gramsPerPiece: piecesByName[ShoppingPlanner.key(item.name)]))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("закончилось")
                                .foregroundStyle(Theme.calories)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in
                let names = offsets.map { pantry[$0].name }
                perform("Запас не изменён.") {
                    for name in names { try ShoppingPlanner.setPantry(name: name, grams: 0, in: context) }
                }
            }
        } footer: {
            if !pantry.isEmpty {
                Text("Нажмите на продукт, чтобы изменить количество. Смахните влево, чтобы убрать.")
            }
        }

        Section {
            Toggle("Списывать съеденное", isOn: $autoConsume)
                .accessibilityIdentifier("pantry-auto-consume")
        } footer: {
            Text("Когда вы записываете еду в дневник, её количество вычитается из «Дома есть» по названию продукта. Удаление записи из дневника запас не возвращает.")
        }
    }

    // MARK: - Действия

    private func delete(_ rows: [ShoppingItem]) {
        DataStore.perform(context, action: "delete shopping item", failure: "Строка не удалена.") {
            rows.forEach { context.delete($0) }
        }
    }

    private func perform(_ failure: String, _ action: () throws -> Void) {
        do {
            try action()
        } catch {
            SaveErrorPresenter.report(failure)
        }
    }
}

/// Что редактируем в окне количества.
struct AmountEditorRequest: Identifiable {
    enum Kind { case shopping, pantry }
    let id = UUID()
    let kind: Kind
    var name: String = ""
    var grams: Double = 0
}

/// Окно: продукт (с подсказками из базы) и количество в граммах или штуках.
struct AmountEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Food.name) private var foods: [Food]

    let request: AmountEditorRequest
    @State private var name: String
    @State private var amount: String
    @State private var byPieces = false
    @State private var error: String?

    init(request: AmountEditorRequest) {
        self.request = request
        _name = State(initialValue: request.name)
        _amount = State(initialValue: request.grams > 0 ? Fmt.compact(request.grams) : "")
    }

    private var isEditing: Bool { !request.name.isEmpty }

    private var piece: Double? {
        foods.first { ShoppingPlanner.key($0.name) == ShoppingPlanner.key(name) }?.gramsPerPiece.flatMap { $0 > 0 ? $0 : nil }
    }

    private var suggestions: [Food] {
        let text = name.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { return [] }
        return Array(foods.filter { $0.name.localizedCaseInsensitiveContains(text) && $0.name != name }.prefix(6))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Продукт") {
                    TextField("Например, гречка", text: $name)
                        .disabled(isEditing)
                    ForEach(suggestions) { food in
                        Button(food.name) { name = food.name }
                    }
                }
                Section {
                    TextField(byPieces ? "Штук" : "Граммы", text: $amount)
                        .keyboardType(.decimalPad)
                    if piece != nil {
                        Picker("Единица", selection: $byPieces) {
                            Text("г").tag(false)
                            Text("шт").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Количество")
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            .midnightList()
            .navigationTitle(request.kind == .pantry ? "Дома есть" : "Купить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save) }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let value = Double(amount.replacingOccurrences(of: ",", with: ".")) ?? 0
        let grams = byPieces ? value * (piece ?? 0) : value
        guard grams > 0 else {
            error = ShoppingError.invalid.errorDescription
            return
        }
        do {
            switch request.kind {
            case .pantry: try ShoppingPlanner.setPantry(name: name, grams: grams, in: context)
            case .shopping: try ShoppingPlanner.addManual(name: name, grams: grams, in: context)
            }
            dismiss()
        } catch let failure as ShoppingError {
            error = failure.errorDescription
        } catch {
            self.error = "Не удалось сохранить."
        }
    }
}

/// Выбор блюд на неделю: сколько раз готовить каждое блюдо из «Моего меню».
struct WeekMenuPlanView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Meal.name) private var meals: [Meal]

    @State private var portions: [PersistentIdentifier: Double] = [:]

    private var selections: [MenuSelection] {
        meals.compactMap { meal in
            let count = portions[meal.persistentModelID] ?? 0
            return count > 0 ? MenuSelection(meal: meal, portions: count) : nil
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if meals.isEmpty {
                    Text("В «Моём меню» пока нет блюд. Создайте блюдо в окне добавления еды → «Моё меню».")
                        .foregroundStyle(.secondary)
                }
                Section {
                    ForEach(meals) { meal in
                        let count = portions[meal.persistentModelID] ?? 0
                        Stepper(value: Binding(
                            get: { count },
                            set: { portions[meal.persistentModelID] = $0 }
                        ), in: 0...21, step: 1) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meal.name)
                                Text(count == 0 ? "не готовить" : "\(Fmt.compact(count)) раз за неделю")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    if !meals.isEmpty {
                        Text("Один раз — всё блюдо целиком, как оно сохранено в меню.")
                    }
                }
            }
            .midnightList()
            .navigationTitle("Меню на неделю")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Посчитать") {
                        do {
                            try ShoppingPlanner.rebuild(from: selections, in: context)
                            dismiss()
                        } catch {
                            SaveErrorPresenter.report("Список покупок не пересчитан.")
                        }
                    }
                    .disabled(selections.isEmpty)
                }
            }
        }
    }
}

#Preview {
    NavigationStack { ShoppingView() }
        .modelContainer(for: AppSchema.models, inMemory: true)
}
