import SwiftUI
import SwiftData

/// «Меню на неделю»: цель → готовые блюда на 7 дней → что есть дома → закуп.
struct WeeklyMenuView: View {
    @Query private var settings: [UserSettings]

    @State private var menu: WeeklyMenu? = WeeklyMenuPlanner.load()
    @State private var goal: BodyGoal = .lose
    @State private var didSetGoal = false
    @State private var picking: DayPick?
    @State private var confirmEmpty = false

    struct DayPick: Identifiable {
        let day: Int
        var id: Int { day }
    }

    private var goals: Goals { Goals(settings: settings.first) }
    private var dayKcal: Double { Double(goals.calories) }

    var body: some View {
        List {
            goalSection
            if let menu {
                batchSection(menu)
                ForEach(Array(menu.days.enumerated()), id: \.offset) { index, meals in
                    daySection(menu: menu, index: index, meals: meals)
                }
            }
        }
        .midnightList()
        .navigationTitle("Меню на неделю")
        .sheet(item: $picking) { pick in
            RecipePickSheet(goal: menu?.goal ?? goal, dayTitle: menu.map { title($0.date(ofDay: pick.day)) } ?? "") { recipe, type, servings in
                guard let current = menu else { return }
                save(WeeklyMenuPlanner.add(to: current, day: pick.day, recipeID: recipe.id, mealType: type, servings: servings))
            }
        }
        .confirmationDialog("Начать неделю с чистого листа?", isPresented: $confirmEmpty, titleVisibility: .visible) {
            Button("Да, выберу блюда сам") { save(WeeklyMenuPlanner.empty(goal: goal, startDay: .now)) }
        } message: {
            Text("Текущее меню заменится пустыми днями. Дневник и покупки не изменятся.")
        }
        .safeAreaInset(edge: .bottom) {
            if let menu, menu.days.contains(where: { !$0.isEmpty }) {
                NavigationLink {
                    MenuPantryCheckView(menu: Binding(
                        get: { self.menu ?? menu },
                        set: { self.menu = $0; WeeklyMenuPlanner.save($0) }
                    ))
                } label: {
                    Label("Дальше: что есть дома", systemImage: "house.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(Theme.onAccent)
                        .background(Theme.accent, in: Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .accessibilityIdentifier("menu-next-pantry")
            }
        }
        .onAppear {
            guard !didSetGoal else { return }
            didSetGoal = true
            if let menu {
                goal = menu.goal
            } else if let saved = settings.first.flatMap({ BodyGoal(rawValue: $0.goalRaw) }) {
                goal = saved
            }
        }
    }

    private var goalSection: some View {
        Section {
            Picker("Цель", selection: $goal) {
                ForEach(BodyGoal.allCases) { Text(WeeklyMenuPlanner.goalTitle($0)).tag($0) }
            }
            .accessibilityIdentifier("menu-goal")
            Button(menu == nil ? "Собрать готовое меню на неделю" : "Собрать готовое заново") { build() }
                .buttonStyle(.formaPrimary)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("menu-build")
            Button("Выбрать блюда самому по дням") {
                if menu?.days.contains(where: { !$0.isEmpty }) == true {
                    confirmEmpty = true
                } else {
                    save(WeeklyMenuPlanner.empty(goal: goal, startDay: .now))
                }
            }
            .buttonStyle(.formaGlass)
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("menu-manual")
        } header: {
            Text("Цель")
        } footer: {
            Text("Норма из ваших настроек: ≈ \(goals.calories) ккал и \(goals.protein) г белка в день. Готовое меню подберёт блюда само. В любом дне можно добавить, заменить или убрать блюдо, а также поменять порции.")
        }
    }

    @ViewBuilder
    private func batchSection(_ menu: WeeklyMenu) -> some View {
        let batches = WeeklyMenuPlanner.batchCooking(menu)
        if !batches.isEmpty {
            Section("Приготовить заранее") {
                ForEach(batches, id: \.recipe.id) { batch in
                    HStack(alignment: .top) {
                        Text(batch.recipe.emoji)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(batch.recipe.title)
                            Text("\(batch.times) раз на ≈ \(Fmt.compact(batch.portionsPerTime)) порц. · в меню \(Fmt.compact(batch.servingsInMenu)) порц.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func daySection(menu: WeeklyMenu, index: Int, meals: [PlannedMeal]) -> some View {
        let date = menu.date(ofDay: index)
        return Section {
            ForEach(Array(meals.enumerated()), id: \.offset) { mealIndex, meal in
                if let recipe = meal.recipe {
                    NavigationLink {
                        RecipeDetailView(recipe: recipe, day: date, mealType: meal.mealType, servings: meal.servings)
                    } label: {
                        mealRow(meal: meal, recipe: recipe)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Убрать") { save(WeeklyMenuPlanner.remove(from: menu, day: index, index: mealIndex)) }
                            .tint(.red)
                        Button("Заменить") { replace(day: index, meal: mealIndex) }
                            .tint(.indigo)
                    }
                    .contextMenu {
                        Button {
                            replace(day: index, meal: mealIndex)
                        } label: {
                            Label("Заменить блюдо", systemImage: "arrow.triangle.2.circlepath")
                        }
                        Button {
                            save(WeeklyMenuPlanner.setServings(in: menu, day: index, index: mealIndex, servings: meal.servings + 0.5))
                        } label: {
                            Label("Порций больше (+0,5)", systemImage: "plus")
                        }
                        Button {
                            save(WeeklyMenuPlanner.setServings(in: menu, day: index, index: mealIndex, servings: meal.servings - 0.5))
                        } label: {
                            Label("Порций меньше (−0,5)", systemImage: "minus")
                        }
                        Button(role: .destructive) {
                            save(WeeklyMenuPlanner.remove(from: menu, day: index, index: mealIndex))
                        } label: {
                            Label("Убрать из меню", systemImage: "trash")
                        }
                    }
                }
            }
            Button {
                picking = DayPick(day: index)
            } label: {
                Label("Добавить блюдо", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("menu-add-\(index)")
            if meals.isEmpty, index > 0, !menu.days[index - 1].isEmpty {
                Button {
                    save(WeeklyMenuPlanner.copyDay(in: menu, from: index - 1, to: index))
                } label: {
                    Label("Как вчера", systemImage: "doc.on.doc")
                }
            }
        } header: {
            HStack {
                Text(title(date))
                Spacer()
                Text("\(Fmt.int(WeeklyMenuPlanner.kcal(meals))) ккал · Б \(Fmt.int(WeeklyMenuPlanner.protein(meals)))")
                    .monospacedDigit()
            }
        }
    }

    private func mealRow(meal: PlannedMeal, recipe: Recipe) -> some View {
        HStack(spacing: 12) {
            Text(recipe.emoji).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.title).lineLimit(2)
                Text("\(meal.mealType.title) · \(Fmt.compact(meal.servings)) порц. · \(Fmt.int(recipe.kcal * meal.servings)) ккал · Б \(Fmt.int(recipe.protein * meal.servings)) · \(recipe.minutes) мин")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func title(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month())
    }

    private func save(_ next: WeeklyMenu) {
        menu = next
        WeeklyMenuPlanner.save(next)
    }

    private func build() {
        let variant = menu.map { $0.goal == goal ? $0.variant + 1 : 0 } ?? 0
        let next = WeeklyMenuPlanner.make(goal: goal, dayKcal: dayKcal, startDay: .now, variant: variant)
        menu = next
        WeeklyMenuPlanner.save(next)
    }

    private func replace(day: Int, meal: Int) {
        guard let current = menu else { return }
        let next = WeeklyMenuPlanner.replace(in: current, day: day, index: meal, dayKcal: dayKcal)
        menu = next
        WeeklyMenuPlanner.save(next)
    }
}

/// Шаг 2: отметить, что уже есть дома, и составить закуп.
struct MenuPantryCheckView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PantryItem.name) private var pantry: [PantryItem]
    @Binding var menu: WeeklyMenu

    @State private var savedCount: Int?
    @State private var error: String?

    private var stock: [(name: String, grams: Double)] { pantry.map { ($0.name, $0.grams) } }
    private var needs: [ShoppingNeed] { WeeklyMenuPlanner.needs(menu) }
    private var toBuy: [ShoppingNeed] { WeeklyMenuPlanner.toBuy(menu, pantry: stock) }

    var body: some View {
        List {
            Section {
                ForEach(needs, id: \.name) { need in
                    let key = ShoppingPlanner.key(need.name)
                    let inStock = WeeklyMenuPlanner.stock(need.name, pantry: stock)
                    Toggle(isOn: Binding(
                        get: { menu.atHome.contains(key) },
                        set: { on in
                            if on { menu.atHome.insert(key) } else { menu.atHome.remove(key) }
                            savedCount = nil
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(need.name)
                            Text(amount(need))
                                .font(.caption).foregroundStyle(.secondary)
                            if inStock > 0 {
                                Text("В «Дома есть»: \(Fmt.compact(inStock)) г — учтётся")
                                    .font(.caption).foregroundStyle(Theme.positive)
                            }
                        }
                    }
                }
            } header: {
                Text("Нужно на неделю")
            } footer: {
                Text("Включите то, что уже есть дома в нужном количестве — этого не будет в закупе. Запасы из «Дома есть» вычитаются сами.")
            }

            let seasonings = WeeklyMenuPlanner.seasonings(menu)
            if !seasonings.isEmpty {
                Section("Проверьте сами") {
                    Text(seasonings.joined(separator: ", ").capitalizedFirst)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Составить список покупок (\(toBuy.count))") { save() }
                    .buttonStyle(.formaPrimary)
                    .listRowBackground(Color.clear)
                    .disabled(toBuy.isEmpty)
                    .accessibilityIdentifier("menu-make-list")
                if let savedCount {
                    NavigationLink {
                        ShoppingView()
                    } label: {
                        Label("Готово: \(savedCount) продуктов в «Покупках». Открыть", systemImage: "cart.fill")
                    }
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            } footer: {
                Text("Прежний список из меню заменится. Добавленное вручную и уже купленное останется.")
            }
        }
        .midnightList()
        .navigationTitle("Что есть дома")
    }

    private func amount(_ need: ShoppingNeed) -> String {
        ShoppingPlanner.amountText(grams: need.grams, gramsPerPiece: RecipeShopping.pieceGrams[ShoppingPlanner.key(need.name)])
    }

    private func save() {
        do {
            let list = toBuy
            try ShoppingPlanner.replaceMenuItems(with: list, in: context)
            WeeklyMenuPlanner.save(menu)
            savedCount = list.count
            error = nil
        } catch {
            self.error = "Не удалось сохранить список."
        }
    }
}

/// Выбор блюда из встроенных рецептов для конкретного дня.
struct RecipePickSheet: View {
    @Environment(\.dismiss) private var dismiss
    let goal: BodyGoal
    let dayTitle: String
    let onPick: (Recipe, MealType, Double) -> Void

    @State private var mealType: MealType = .breakfast
    @State private var servings: Double = 1

    private var recipes: [Recipe] {
        RecipeCatalog.all
            .filter { $0.mealTypes.contains(mealType) }
            .sorted { WeeklyMenuPlanner.score($0, goal: goal) > WeeklyMenuPlanner.score($1, goal: goal) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Приём пищи", selection: $mealType) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper("Порций: \(Fmt.compact(servings))", value: $servings, in: 0.5...3, step: 0.5)
                } footer: {
                    Text("Сверху — блюда, которые лучше подходят цели «\(WeeklyMenuPlanner.goalTitle(goal))».")
                }
                Section {
                    ForEach(recipes) { recipe in
                        Button {
                            onPick(recipe, mealType, servings)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Text(recipe.emoji).font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(recipe.title).foregroundStyle(.primary)
                                    Text("\(Fmt.int(recipe.kcal * servings)) ккал · Б \(Fmt.int(recipe.protein * servings)) · \(recipe.minutes) мин")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            }
            .midnightList()
            .navigationTitle(dayTitle.isEmpty ? "Добавить блюдо" : dayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

#Preview {
    NavigationStack { WeeklyMenuView() }
}
