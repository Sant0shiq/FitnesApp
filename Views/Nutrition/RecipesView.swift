import SwiftUI
import SwiftData

/// Каталог рецептов: поиск, фильтры по приёму пищи и калорийности.
/// Рецепт добавляется в дневник на выбранный день и приём пищи.
struct RecipesView: View {
    let day: Date
    let mealType: MealType
    var onSaved: () -> Void = {}

    @State private var search = ""
    @State private var mealFilter: MealType?
    @State private var rangeFilter: RecipeCalorieRange?

    init(day: Date, mealType: MealType, onSaved: @escaping () -> Void = {}) {
        self.day = day
        self.mealType = mealType
        self.onSaved = onSaved
        _mealFilter = State(initialValue: mealType)
    }

    private var recipes: [Recipe] {
        RecipeCatalog.filtered(mealType: mealFilter, range: rangeFilter, query: search)
    }

    var body: some View {
        List {
            Section {
                chipsRow {
                    chip("Все", selected: mealFilter == nil) { mealFilter = nil }
                    ForEach(MealType.allCases) { type in
                        chip(type.title, selected: mealFilter == type) { mealFilter = type }
                    }
                }
                chipsRow {
                    chip("Любые ккал", selected: rangeFilter == nil) { rangeFilter = nil }
                    ForEach(RecipeCalorieRange.allCases) { range in
                        chip(range.title, selected: rangeFilter == range) { rangeFilter = range }
                    }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

            Section {
                if recipes.isEmpty {
                    Text("Ничего не нашлось. Сбрось фильтры или измени поиск.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(recipes) { recipe in
                        NavigationLink {
                            RecipeDetailView(recipe: recipe, day: day, mealType: mealFilter ?? mealType, onSaved: onSaved)
                        } label: {
                            RecipeRow(recipe: recipe)
                        }
                    }
                }
            } footer: {
                Text("КБЖУ на порцию, приблизительно.")
            }
        }
        .midnightList()
        .navigationTitle("Рецепты")
        .searchable(text: $search, prompt: "Название или продукт")
        .accessibilityIdentifier("recipes-list")
    }

    private func chipsRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { content() }
                .padding(.horizontal, 16)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(selected ? Theme.onAccent : Color.primary)
                .background(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 12) {
            Text(recipe.emoji)
                .font(.title2)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.title).font(.body.weight(.medium))
                Text("\(Fmt.int(recipe.kcal)) ккал · Б \(Fmt.int(recipe.protein)) · \(recipe.minutes) мин")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Рецепт: ингредиенты, шаги, число порций и добавление в дневник.
struct RecipeDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let recipe: Recipe
    let day: Date
    var onSaved: () -> Void = {}

    @State private var mealType: MealType
    @State private var servings: Double = 1

    init(recipe: Recipe, day: Date, mealType: MealType, servings: Double = 1, onSaved: @escaping () -> Void = {}) {
        self.recipe = recipe
        self.day = day
        self.onSaved = onSaved
        _mealType = State(initialValue: mealType)
        _servings = State(initialValue: servings)
    }

    private var ingredientsTitle: String {
        let portions = RecipeShopping.groceries(for: recipe.id)?.portions ?? 1
        guard portions > 1 else { return "Ингредиенты на 1 порцию" }
        return "Ингредиенты на кастрюлю (≈ \(Fmt.compact(portions)) порц.)"
    }

    private var total: NutritionValues { recipe.nutrition(servings: servings) }
    private var servingsText: String { servings.formatted(.number.precision(.fractionLength(0...1))) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe.emoji).font(.system(size: 44))
                    Text(recipe.title).font(.title2.bold())
                    Text("\(recipe.minutes) мин · порция \(Fmt.int(recipe.servingGrams)) г")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("На \(servingsText) порц.") {
                HStack {
                    value(Fmt.int(total.kcal), "ккал")
                    value(Fmt.int(total.protein), "белки")
                    value(Fmt.int(total.fat), "жиры")
                    value(Fmt.int(total.carbs), "углев.")
                }
                Stepper(value: $servings, in: 0.5...6, step: 0.5) {
                    Text("Порций: \(servingsText)")
                }
                .accessibilityIdentifier("recipe-servings")
                Picker("Приём пищи", selection: $mealType) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
            }

            Section(ingredientsTitle) {
                ForEach(recipe.ingredients, id: \.self) { Text("• \($0)") }
            }

            Section("Как готовить") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)").font(.headline).frame(width: 22)
                        Text(step)
                    }
                }
            }
        }
        .midnightList()
        .navigationTitle("Рецепт")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button(action: add) {
                Text("Добавить в дневник")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent, in: Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .accessibilityIdentifier("recipe-add")
        }
    }

    private func value(_ number: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(number).font(.title3.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func add() {
        let entry = RecipeCatalog.entry(for: recipe, servings: servings, day: day, mealType: mealType)
        let saved = DataStore.perform(context, action: "add recipe", failure: "Рецепт не добавлен.") {
            context.insert(entry)
        }
        guard saved else { return }
        onSaved()
        dismiss()
    }
}

#Preview {
    NavigationStack {
        RecipesView(day: .now, mealType: .breakfast)
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
