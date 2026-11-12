import SwiftUI
import SwiftData

/// «Моё меню»: сохранённые блюда из нескольких продуктов.
/// Открывается внутри NavigationStack выбора продукта.
struct MyMenuView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Meal.name) private var meals: [Meal]

    let day: Date
    let mealType: MealType
    let onSaved: () -> Void

    @State private var showEditor = false
    @State private var pendingDeletion: [Meal]?
    @State private var errorText: String?

    var body: some View {
        List {
            if meals.isEmpty {
                Section {
                    Text("Сохранённых блюд пока нет. Соберите блюдо из продуктов один раз — потом оно добавляется в дневник одним нажатием.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(meals) { meal in
                        NavigationLink {
                            MealPortionView(meal: meal, day: day, mealType: mealType, onSaved: onSaved)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meal.name)
                                Text("\(Fmt.int(meal.nutrition.kcal)) ккал · \(Fmt.macros(meal.nutrition)) · \(Fmt.compact(MealMenuService.totalGrams(of: meal))) г")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                pendingDeletion = [meal]
                            } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                }
            }
        }
        .navigationTitle("Моё меню")
        .navigationBarTitleDisplayMode(.inline)
        .confirmDeletion(
            $pendingDeletion,
            title: "Удалить блюдо?",
            message: "Блюдо исчезнет из «Моего меню». Записи в дневнике останутся."
        ) { items in
            for meal in items {
                delete(meal)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showEditor = true
                } label: {
                    Label("Новое блюдо", systemImage: "plus")
                }
                .accessibilityIdentifier("new-meal")
            }
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                MealEditorView()
            }
        }
        .alert("Не удалось сохранить", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func delete(_ meal: Meal) {
        do {
            try MealMenuService.delete(meal, in: context)
        } catch let error as MealMenuError {
            errorText = error.errorDescription
        } catch {
            errorText = "Не удалось удалить блюдо. Попробуйте ещё раз."
        }
    }
}

/// Выбор порции готового блюда и добавление в дневник.
struct MealPortionView: View {
    @Environment(\.modelContext) private var context

    let meal: Meal
    let day: Date
    let onSaved: () -> Void

    @State private var portions = 1.0
    @State private var mealType: MealType
    @State private var errorText: String?

    init(meal: Meal, day: Date, mealType: MealType, onSaved: @escaping () -> Void) {
        self.meal = meal
        self.day = day
        self.onSaved = onSaved
        _mealType = State(initialValue: mealType)
    }

    private var sortedIngredients: [MealIngredient] {
        meal.ingredients.sorted { $0.foodName < $1.foodName }
    }

    var body: some View {
        Form {
            Section(meal.name) {
                Picker("Порции", selection: $portions) {
                    ForEach(MealMenuService.portionChoices, id: \.self) { choice in
                        Text(MealMenuService.portionTitle(choice)).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Состав") {
                ForEach(sortedIngredients, id: \.persistentModelID) { ingredient in
                    Text("\(ingredient.foodName) — \(Fmt.compact(ingredient.grams * portions)) г")
                }
            }

            Section("Получится") {
                NutritionValuesGrid(values: MealMenuService.nutrition(of: meal, portions: portions))
                Text("≈ \(Fmt.compact(MealMenuService.totalGrams(of: meal) * portions)) г")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Приём пищи") {
                Picker("Приём пищи", selection: $mealType) {
                    ForEach(MealType.allCases) { type in
                        Text(type.title).tag(type)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Button("Добавить в \(mealType.title.lowercased())") {
                    save()
                }
                .accessibilityIdentifier("add-meal-to-diary")
            }
        }
        .navigationTitle(meal.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Не удалось сохранить", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func save() {
        do {
            try MealMenuService.addToDiary(meal, portions: portions, day: day, mealType: mealType, in: context)
            onSaved()
        } catch let error as MealMenuError {
            errorText = error.errorDescription
        } catch {
            errorText = "Не удалось добавить блюдо в дневник. Попробуйте ещё раз."
        }
    }
}

/// Создание нового блюда из продуктов.
struct MealEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private struct DraftRow: Identifiable {
        let id = UUID()
        let food: Food
        var gramsText: String
    }

    @State private var name = ""
    @State private var rows: [DraftRow] = []
    @State private var errorText: String?

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !rows.isEmpty
    }

    private var totals: NutritionValues {
        var sum = NutritionValues.zero
        for row in rows {
            if let grams = NumberParser.parse(row.gramsText) {
                sum = sum + row.food.nutrition(forGrams: grams)
            }
        }
        return sum
    }

    private var totalGrams: Double {
        rows.reduce(0) { $0 + (NumberParser.parse($1.gramsText) ?? 0) }
    }

    var body: some View {
        Form {
            Section("Название") {
                TextField("Например, Курица с рисом", text: $name)
            }

            Section("Продукты") {
                ForEach($rows) { $row in
                    HStack {
                        Text(row.food.name)
                        Spacer()
                        TextField("0", text: $row.gramsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text("г")
                            .foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    rows.remove(atOffsets: offsets)
                }

                NavigationLink {
                    MealIngredientPicker { food in
                        let grams = food.lastGrams ?? food.gramsPerPiece ?? 100
                        rows.append(DraftRow(food: food, gramsText: Fmt.compact(grams)))
                    }
                } label: {
                    Label("Добавить продукт", systemImage: "plus")
                }
            }

            Section("Итого") {
                NutritionValuesGrid(values: totals)
                Text("≈ \(Fmt.compact(totalGrams)) г")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Новое блюдо")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") { save() }
                    .disabled(!canSave)
            }
        }
        .alert("Не удалось сохранить", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func save() {
        let ingredients = rows.map { row in
            MealDraftIngredient(food: row.food, grams: NumberParser.parse(row.gramsText) ?? 0)
        }
        do {
            try MealMenuService.createMeal(name: name, ingredients: ingredients, in: context)
            dismiss()
        } catch let error as MealMenuError {
            errorText = error.errorDescription
        } catch {
            errorText = "Не удалось сохранить блюдо. Попробуйте ещё раз."
        }
    }
}

/// Выбор продукта для ингредиента блюда.
struct MealIngredientPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Food.name) private var foods: [Food]

    let onPick: (Food) -> Void

    @State private var search = ""

    private var filtered: [Food] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return foods }
        return foods.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List(filtered) { food in
            Button {
                onPick(food)
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name)
                        .foregroundStyle(.primary)
                    Text("\(Fmt.int(food.kcalPer100g)) ккал на 100 г")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .searchable(text: $search, prompt: "Найти продукт")
        .navigationTitle("Продукт для блюда")
        .navigationBarTitleDisplayMode(.inline)
    }
}
