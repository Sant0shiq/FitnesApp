import Foundation

/// Одно блюдо в меню на неделю.
struct PlannedMeal: Codable, Equatable, Identifiable {
    var id: String { "\(mealTypeRaw)-\(recipeID)" }
    var mealTypeRaw: String
    var recipeID: String
    var servings: Double

    var mealType: MealType { MealType(rawValue: mealTypeRaw) ?? .snack }
    var recipe: Recipe? { RecipeCatalog.all.first { $0.id == recipeID } }
}

/// Готовое меню на 7 дней из встроенных рецептов. Хранится в UserDefaults, база не меняется.
struct WeeklyMenu: Codable, Equatable {
    var goalRaw: String
    var startDay: Date
    var variant: Int
    var days: [[PlannedMeal]]
    /// Продукты, отмеченные «есть дома» для этого меню (ключи названий).
    var atHome: Set<String> = []

    var goal: BodyGoal { BodyGoal(rawValue: goalRaw) ?? .maintain }

    func date(ofDay index: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: index, to: startDay) ?? startDay
    }
}

/// Приготовить заранее: блюдо на несколько порций.
struct BatchCooking: Equatable {
    let recipe: Recipe
    let servingsInMenu: Double
    let times: Int
    let portionsPerTime: Double
}

enum WeeklyMenuPlanner {
    static let storageKey = "weeklyMenu.plan"
    static let mealOrder: [MealType] = [.breakfast, .lunch, .dinner, .snack]

    /// Доли дневной нормы калорий по приёмам пищи.
    static func share(_ type: MealType) -> Double {
        switch type {
        case .breakfast: return 0.25
        case .lunch: return 0.33
        case .dinner: return 0.30
        case .snack: return 0.12
        }
    }

    static func goalTitle(_ goal: BodyGoal) -> String {
        switch goal {
        case .lose: return "Похудеть без потери мышц"
        case .maintain: return "Держать форму"
        case .gain: return "Набрать мышцы"
        }
    }

    /// Чем выше, тем лучше блюдо подходит цели.
    static func score(_ recipe: Recipe, goal: BodyGoal) -> Double {
        let density = recipe.protein * 4 / max(recipe.kcal, 1)
        switch goal {
        case .lose: return density * 100 - recipe.fat * 0.3
        case .maintain: return density * 60 + 10
        case .gain: return recipe.protein + recipe.kcal / 25
        }
    }

    static func candidates(for type: MealType, goal: BodyGoal) -> [Recipe] {
        let list = RecipeCatalog.all.filter { $0.mealTypes.contains(type) && RecipeShopping.groceries(for: $0.id) != nil }
        let sorted = list.sorted {
            let a = score($0, goal: goal), b = score($1, goal: goal)
            return a == b ? $0.id < $1.id : a > b
        }
        // Для похудения — лучшая по белку часть списка, для остальных целей — всё.
        let limit = goal == .lose ? max(4, Int((Double(sorted.count) * 0.7).rounded(.up))) : sorted.count
        return Array(sorted.prefix(limit))
    }

    /// Порции, чтобы приём пищи был близок к своей доле нормы: от 1 до 2 с шагом 0,5.
    static func servings(for recipe: Recipe, type: MealType, dayKcal: Double) -> Double {
        let target = dayKcal * share(type)
        let raw = target / max(recipe.kcal, 1)
        return min(2, max(1, (raw * 2).rounded() / 2))
    }

    static func make(goal: BodyGoal, dayKcal: Double, startDay: Date, variant: Int = 0, calendar: Calendar = .current) -> WeeklyMenu {
        let start = calendar.startOfDay(for: startDay)
        var days: [[PlannedMeal]] = []
        var lists: [MealType: [Recipe]] = [:]
        for type in mealOrder { lists[type] = candidates(for: type, goal: goal) }

        for day in 0..<7 {
            var meals: [PlannedMeal] = []
            var used: Set<String> = []
            for (offset, type) in mealOrder.enumerated() {
                guard let list = lists[type], !list.isEmpty else { continue }
                var index = (day + variant * 3 + offset * 2) % list.count
                var recipe = list[index]
                var tries = 0
                while used.contains(recipe.id) || (days.last?.contains { $0.recipeID == recipe.id && $0.mealType == type } ?? false),
                      tries < list.count {
                    index = (index + 1) % list.count
                    recipe = list[index]
                    tries += 1
                }
                used.insert(recipe.id)
                meals.append(PlannedMeal(mealTypeRaw: type.rawValue, recipeID: recipe.id,
                                         servings: servings(for: recipe, type: type, dayKcal: dayKcal)))
            }
            // Если до нормы далеко, добавляется второй перекус.
            if let snacks = lists[.snack], !snacks.isEmpty, kcal(meals) < dayKcal * 0.88 {
                if let extra = snacks.first(where: { !used.contains($0.id) }) ?? snacks.first {
                    meals.append(PlannedMeal(mealTypeRaw: MealType.snack.rawValue, recipeID: extra.id, servings: 1))
                }
            }
            days.append(meals)
        }
        return WeeklyMenu(goalRaw: goal.rawValue, startDay: start, variant: variant, days: days)
    }

    /// Пустая неделя: блюда выбираются самим пользователем по дням.
    static func empty(goal: BodyGoal, startDay: Date, calendar: Calendar = .current) -> WeeklyMenu {
        WeeklyMenu(goalRaw: goal.rawValue, startDay: calendar.startOfDay(for: startDay), variant: 0,
                   days: Array(repeating: [], count: 7))
    }

    /// Добавить блюдо в день. Приёмы пищи остаются по порядку: завтрак, обед, ужин, перекус.
    static func add(to menu: WeeklyMenu, day: Int, recipeID: String, mealType: MealType, servings: Double = 1) -> WeeklyMenu {
        guard menu.days.indices.contains(day), RecipeCatalog.all.contains(where: { $0.id == recipeID }) else { return menu }
        var result = menu
        result.days[day].append(PlannedMeal(mealTypeRaw: mealType.rawValue, recipeID: recipeID,
                                            servings: min(3, max(0.5, servings))))
        let order = Dictionary(uniqueKeysWithValues: mealOrder.enumerated().map { ($1, $0) })
        result.days[day] = result.days[day].enumerated().sorted {
            let a = order[$0.element.mealType] ?? 9, b = order[$1.element.mealType] ?? 9
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
        return result
    }

    static func remove(from menu: WeeklyMenu, day: Int, index: Int) -> WeeklyMenu {
        guard menu.days.indices.contains(day), menu.days[day].indices.contains(index) else { return menu }
        var result = menu
        result.days[day].remove(at: index)
        return result
    }

    static func setServings(in menu: WeeklyMenu, day: Int, index: Int, servings: Double) -> WeeklyMenu {
        guard menu.days.indices.contains(day), menu.days[day].indices.contains(index) else { return menu }
        var result = menu
        result.days[day][index].servings = min(3, max(0.5, servings))
        return result
    }

    /// Скопировать блюда одного дня в другой (заменяет блюда того дня).
    static func copyDay(in menu: WeeklyMenu, from: Int, to: Int) -> WeeklyMenu {
        guard menu.days.indices.contains(from), menu.days.indices.contains(to), from != to else { return menu }
        var result = menu
        result.days[to] = menu.days[from]
        return result
    }

    static func kcal(_ meals: [PlannedMeal]) -> Double {
        meals.reduce(0) { $0 + ($1.recipe?.kcal ?? 0) * $1.servings }
    }

    static func protein(_ meals: [PlannedMeal]) -> Double {
        meals.reduce(0) { $0 + ($1.recipe?.protein ?? 0) * $1.servings }
    }

    /// Заменить блюдо следующим подходящим для того же приёма пищи.
    static func replace(in menu: WeeklyMenu, day: Int, index: Int, dayKcal: Double) -> WeeklyMenu {
        guard menu.days.indices.contains(day), menu.days[day].indices.contains(index) else { return menu }
        var result = menu
        let meal = menu.days[day][index]
        let list = candidates(for: meal.mealType, goal: menu.goal)
        guard list.count > 1 else { return menu }
        let taken = Set(menu.days[day].map(\.recipeID))
        let start = list.firstIndex { $0.id == meal.recipeID } ?? -1
        for step in 1...list.count {
            let next = list[(start + step + list.count) % list.count]
            if next.id != meal.recipeID && !taken.contains(next.id) {
                result.days[day][index] = PlannedMeal(mealTypeRaw: meal.mealTypeRaw, recipeID: next.id,
                                                      servings: servings(for: next, type: meal.mealType, dayKcal: dayKcal))
                return result
            }
        }
        return menu
    }

    // MARK: - Закуп

    /// Сколько раз готовить каждое блюдо: блюда на кастрюлю готовятся целиком.
    static func batches(_ menu: WeeklyMenu) -> [(recipe: Recipe, servings: Double, times: Int)] {
        var totals: [String: Double] = [:]
        for meal in menu.days.flatMap({ $0 }) { totals[meal.recipeID, default: 0] += meal.servings }
        return totals.compactMap { id, servings in
            guard let recipe = RecipeCatalog.all.first(where: { $0.id == id }),
                  let groceries = RecipeShopping.groceries(for: id) else { return nil }
            let times = Int((servings / groceries.portions - 0.001).rounded(.up))
            return (recipe, servings, max(1, times))
        }
        .sorted { $0.recipe.title < $1.recipe.title }
    }

    /// Блюда, которые удобно сварить заранее на несколько дней.
    static func batchCooking(_ menu: WeeklyMenu) -> [BatchCooking] {
        batches(menu).compactMap { entry in
            guard let portions = RecipeShopping.groceries(for: entry.recipe.id)?.portions, portions > 1 else { return nil }
            return BatchCooking(recipe: entry.recipe, servingsInMenu: entry.servings, times: entry.times, portionsPerTime: portions)
        }
    }

    /// Все продукты на неделю.
    static func needs(_ menu: WeeklyMenu) -> [ShoppingNeed] {
        var total: [String: Double] = [:]
        var names: [String: String] = [:]
        for entry in batches(menu) {
            guard let groceries = RecipeShopping.groceries(for: entry.recipe.id) else { continue }
            // Блюдо на 1 порцию масштабируется по порциям, кастрюля — целыми разами.
            let factor = groceries.portions > 1 ? Double(entry.times) : entry.servings
            for item in groceries.items {
                let k = ShoppingPlanner.key(item.name)
                total[k, default: 0] += item.grams * factor
                if names[k] == nil { names[k] = item.name }
            }
        }
        return total.compactMap { k, grams in names[k].map { ShoppingNeed(name: $0, grams: grams.rounded(.up)) } }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    static func seasonings(_ menu: WeeklyMenu) -> [String] {
        let all = batches(menu).flatMap { RecipeShopping.groceries(for: $0.recipe.id)?.seasonings ?? [] }
        return Array(Set(all)).sorted()
    }

    /// Ключ для сравнения с «Дома есть»: без регистра и уточнений в скобках.
    static func looseKey(_ name: String) -> String {
        var text = name.lowercased()
        while let open = text.firstIndex(of: "("), let close = text[open...].firstIndex(of: ")") {
            text.removeSubrange(open...close)
        }
        return text.replacingOccurrences(of: "ё", with: "е")
            .split(whereSeparator: { $0 == " " || $0 == "," }).joined(separator: " ")
    }

    /// Сколько продукта уже лежит в «Дома есть».
    static func stock(_ name: String, pantry: [(name: String, grams: Double)]) -> Double {
        let k = looseKey(name)
        return pantry.filter { looseKey($0.name) == k }.reduce(0) { $0 + max(0, $1.grams) }
    }

    /// Что купить: всё на неделю минус отмеченное «есть дома» и минус запасы.
    static func toBuy(_ menu: WeeklyMenu, pantry: [(name: String, grams: Double)]) -> [ShoppingNeed] {
        needs(menu).compactMap { need in
            if menu.atHome.contains(ShoppingPlanner.key(need.name)) { return nil }
            let lack = need.grams - stock(need.name, pantry: pantry)
            return lack > 0.5 ? ShoppingNeed(name: need.name, grams: lack.rounded(.up)) : nil
        }
    }

    // MARK: - Хранение

    static func load(defaults: UserDefaults = .standard) -> WeeklyMenu? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(WeeklyMenu.self, from: data)
    }

    static func save(_ menu: WeeklyMenu?, defaults: UserDefaults = .standard) {
        guard let menu, let data = try? JSONEncoder().encode(menu) else {
            defaults.removeObject(forKey: storageKey)
            return
        }
        defaults.set(data, forKey: storageKey)
    }
}
