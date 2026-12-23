import Foundation

/// Оценка порции «по руке», когда весов нет рядом: ладонь, кулак, горсть, большой палец.
/// Это грубый ориентир для средней взрослой руки, а не измерение: вес можно поправить вручную.
enum HandPortion: String, CaseIterable {
    /// Ладонь без пальцев, толщиной с ладонь: мясо, рыба.
    case palm
    /// Кулак: гарнир, крупы, овощи, фрукты, творог.
    case fist
    /// Горсть (сложенная ладонь): орехи, сухофрукты, снеки.
    case handful
    /// Большой палец: масло, паста, соусы.
    case thumb

    func title(count: Int) -> String {
        switch self {
        case .palm: return count == 1 ? "1 ладонь" : "\(count) ладони"
        case .fist: return count == 1 ? "1 кулак" : "\(count) кулака"
        case .handful: return count == 1 ? "1 горсть" : "\(count) горсти"
        case .thumb: return count == 1 ? "1 палец" : "\(count) пальца"
        }
    }

    var explanation: String {
        switch self {
        case .palm: return "Ладонь — кусок размером и толщиной с ладонь без пальцев."
        case .fist: return "Кулак — объём со сжатый кулак."
        case .handful: return "Горсть — сколько помещается в сложенную ладонь."
        case .thumb: return "Палец — объём с большой палец целиком."
        }
    }
}

struct HandAmount: Equatable {
    let portion: HandPortion
    /// Граммов на одну ладонь/кулак/горсть/палец для этого продукта.
    let grams: Double

    func options() -> [(title: String, grams: Double)] {
        [1, 2].map { (title: portion.title(count: $0), grams: grams * Double($0)) }
    }
}

enum HandPortions {
    private static let nutWords = ["орех", "миндал", "фисташ", "кешью", "арахис", "семечк", "изюм", "курага", "чернослив", "финик", "сухофрукт"]
    private static let fatWords = ["масло", "паста", "майонез", "соус", "кетчуп"]
    private static let curdWords = ["творог", "йогурт", "сузьма", "катык"]

    /// Подходящая мерка для продукта. nil — для штучных продуктов, готовых блюд и напитков
    /// (у них уже есть штуки и порции) и там, где рука ничего не скажет.
    static func amount(name: String, category: String, gramsPerPiece: Double?) -> HandAmount? {
        if let piece = gramsPerPiece, piece > 0 { return nil }
        if category == FoodPortions.readyMealCategory || category == "Напитки" { return nil }
        let lower = name.lowercased()
        if fatWords.contains(where: lower.contains) {
            return HandAmount(portion: .thumb, grams: lower.contains("масло") ? 10 : 15)
        }
        if nutWords.contains(where: lower.contains) { return HandAmount(portion: .handful, grams: 30) }
        switch category {
        case "Мясо и рыба":
            return HandAmount(portion: .palm, grams: 100)
        case "Крупы и гарниры", "Гарниры готовые":
            // Сухая крупа: кулак готового гарнира ≈ 50 г сухой.
            let dry = lower.contains("сух") || lower.contains("сыр")
            return HandAmount(portion: .fist, grams: dry ? 50 : 150)
        case "Овощи и фрукты":
            return HandAmount(portion: .fist, grams: 120)
        case "Молочные и яйца":
            return curdWords.contains(where: lower.contains) ? HandAmount(portion: .fist, grams: 150) : nil
        case "Сладости и снеки":
            return HandAmount(portion: .handful, grams: 30)
        default:
            return nil
        }
    }
}
