import Foundation

/// Обычная порция готового блюда: тарелка (порция) или штука.
/// Это ориентир для быстрого ввода, а не измерение: вес всегда можно поправить вручную.
struct PortionPreset: Equatable {
    enum Unit: Equatable {
        case portion
        case piece
    }

    let unit: Unit
    /// Вес одной порции или одной штуки, г.
    let grams: Double
    /// Сколько порций или штук подставлять по умолчанию.
    var defaultCount: Double = 1

    /// Вес, который подставляется при первом добавлении блюда.
    var defaultGrams: Double { grams * defaultCount }

    /// Кнопки быстрого выбора: доли порции или число штук.
    var quickCounts: [Double] {
        switch unit {
        case .portion: return [0.5, 1, 1.5, 2]
        case .piece: return [1, 2, 3, 4, 5, 6]
        }
    }

    /// «½ порции», «1 порция», «1,5 порции», «3 шт».
    func title(count: Double) -> String {
        switch unit {
        case .piece:
            return "\(Fmt.compact(count)) шт"
        case .portion:
            if count == 0.5 { return "½ порции" }
            if count == 1 { return "1 порция" }
            return "\(Fmt.compact(count)) порции"
        }
    }

    /// «порция ≈ 300 г» / «1 шт ≈ 45 г».
    var unitDescription: String {
        switch unit {
        case .portion: return "порция ≈ \(Fmt.compact(grams)) г"
        case .piece: return "1 шт ≈ \(Fmt.compact(grams)) г"
        }
    }
}

/// Обычные порции встроенных готовых блюд. Схема данных не меняется: порции описаны в коде
/// и подбираются по названию из встроенной базы; для остальных готовых блюд — порция по умолчанию.
enum FoodPortions {
    static let readyMealCategory = "Готовые блюда"
    static let defaultPortionGrams = 300.0

    static let approximationNote =
        "КБЖУ и вес порции приблизительные: зависят от рецепта и количества масла. Для точности взвесьте порцию."

    /// Ориентировочные порции по названиям из `FoodSeeder`.
    static let presets: [String: PortionPreset] = [
        "Плов узбекский (примерно)": PortionPreset(unit: .portion, grams: 300),
        "Мастава (примерно)": PortionPreset(unit: .portion, grams: 350),
        "Шурпа с говядиной (примерно)": PortionPreset(unit: .portion, grams: 400),
        "Лагман (примерно)": PortionPreset(unit: .portion, grams: 400),
        "Манты с мясом (примерно)": PortionPreset(unit: .piece, grams: 45, defaultCount: 5),
        "Самса с мясом (примерно)": PortionPreset(unit: .piece, grams: 110, defaultCount: 2),
        "Суп рисовый (примерно)": PortionPreset(unit: .portion, grams: 350),
        "Суп куриный с лапшой (примерно)": PortionPreset(unit: .portion, grams: 350),
        "Борщ с мясом (примерно)": PortionPreset(unit: .portion, grams: 350),
        "Димлама (примерно)": PortionPreset(unit: .portion, grams: 350),
        "Долма (примерно)": PortionPreset(unit: .piece, grams: 40, defaultCount: 6),
        "Котлеты мясные жареные (примерно)": PortionPreset(unit: .piece, grams: 90, defaultCount: 2),
        "Курица тушёная (примерно)": PortionPreset(unit: .portion, grams: 200),
        "Омлет с молоком (примерно)": PortionPreset(unit: .portion, grams: 150),
        "Картофельное пюре (примерно)": PortionPreset(unit: .portion, grams: 200),
        "Салат ачичук (примерно)": PortionPreset(unit: .portion, grams: 150),
        "Салат оливье (примерно)": PortionPreset(unit: .portion, grams: 200),
        "Шаурма с курицей (примерно)": PortionPreset(unit: .piece, grams: 350),
        "Бургер (примерно)": PortionPreset(unit: .piece, grams: 220),
        "Пицца (примерно)": PortionPreset(unit: .piece, grams: 110, defaultCount: 2),
        "Хот-дог (примерно)": PortionPreset(unit: .piece, grams: 130),
        "Куриные наггетсы (примерно)": PortionPreset(unit: .piece, grams: 18, defaultCount: 6),
        "Пельмени варёные (примерно)": PortionPreset(unit: .portion, grams: 250),
        "Чучвара (примерно)": PortionPreset(unit: .portion, grams: 300),
        "Хоним (примерно)": PortionPreset(unit: .portion, grams: 300),
        "Нарын (примерно)": PortionPreset(unit: .portion, grams: 300),
        "Казан-кабоб (примерно)": PortionPreset(unit: .portion, grams: 300),
        "Шашлык из баранины (примерно)": PortionPreset(unit: .piece, grams: 120, defaultCount: 2),
        "Шашлык куриный (примерно)": PortionPreset(unit: .piece, grams: 120, defaultCount: 2),
        "Сырники (примерно)": PortionPreset(unit: .piece, grams: 60, defaultCount: 3),
        "Блины (примерно)": PortionPreset(unit: .piece, grams: 50, defaultCount: 3),
        "Яичница из двух яиц (примерно)": PortionPreset(unit: .portion, grams: 110),
        "Салат Цезарь (примерно)": PortionPreset(unit: .portion, grams: 200)
    ]

    /// Порция для продукта. nil — обычный весовой продукт или продукт со своим весом штуки
    /// (для него уже работают кнопки «1 шт, 2 шт…»).
    static func preset(name: String, category: String, gramsPerPiece: Double?) -> PortionPreset? {
        if let piece = gramsPerPiece, piece > 0 { return nil }
        guard category == readyMealCategory else { return nil }
        return presets[name] ?? PortionPreset(unit: .portion, grams: defaultPortionGrams)
    }

    static func preset(for food: Food) -> PortionPreset? {
        preset(name: food.name, category: food.category, gramsPerPiece: food.gramsPerPiece)
    }

    /// Готовые блюда всегда считаются приблизительно.
    static func isApproximate(category: String) -> Bool {
        category == readyMealCategory
    }
}
