import Foundation

/// Продукт базы в виде, удобном для разбора речи (без SwiftData).
struct VoiceFoodRef: Equatable {
    let name: String
    var category: String = ""
    var gramsPerPiece: Double? = nil
}

/// Одна позиция, распознанная из фразы. Перед записью пользователь проверяет и подтверждает.
struct VoiceFoodItem: Equatable, Identifiable {
    let id = UUID()
    /// Кусок фразы, из которого получена позиция.
    let phrase: String
    /// Найденный продукт; nil — ничего похожего в базе нет.
    let foodName: String?
    let grams: Double
    /// Как поняли количество: «2 шт», «1 чашка», «150 г».
    let amountText: String

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.phrase == rhs.phrase && lhs.foodName == rhs.foodName && lhs.grams == rhs.grams && lhs.amountText == rhs.amountText
    }
}

/// Разбор фразы вроде «150 грамм гречки, два яйца и чашка кофе» на позиции из базы продуктов.
/// Работает без сети и без AI: числа, единицы и совпадение слов с названиями продуктов.
enum VoiceFoodParser {
    enum Unit: Equatable {
        case grams, pieces, portion, cup, glass, bowl, piala, spoon, slice

        var defaultGrams: Double {
            switch self {
            case .grams: return 1
            case .pieces, .slice: return 50
            case .portion: return 250
            case .cup, .glass: return 250
            case .bowl: return 400
            case .piala: return 150
            case .spoon: return 15
            }
        }

        func title(_ count: Double) -> String {
            let n = Fmt.compact(count)
            switch self {
            case .grams: return "\(n) г"
            case .pieces: return "\(n) шт"
            case .portion: return "\(n) порц."
            case .cup: return "\(n) чаш."
            case .glass: return "\(n) стак."
            case .bowl: return "\(n) коса"
            case .piala: return "\(n) пиала"
            case .spoon: return "\(n) ст. л."
            case .slice: return "\(n) кус."
            }
        }
    }

    static let wordNumbers: [String: Double] = [
        "один": 1, "одна": 1, "одно": 1, "одну": 1, "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5,
        "шесть": 6, "семь": 7, "восемь": 8, "девять": 9, "десять": 10, "пол": 0.5, "половина": 0.5,
        "половину": 0.5, "половинка": 0.5, "полтора": 1.5, "полторы": 1.5, "сто": 100, "двести": 200,
        "триста": 300, "пятьсот": 500
    ]

    /// Слова, которые не относятся к продукту.
    static let stopWords: Set<String> = [
        "я", "съел", "съела", "поел", "поела", "выпил", "выпила", "скушал", "скушала", "ел", "ела", "пил", "пила",
        "на", "в", "за", "еще", "ещё", "примерно", "около", "где-то", "сегодня", "завтрак", "обед", "ужин", "перекус",
        "немного", "штук", "штуки", "штука", "шт"
    ]

    static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
    }

    /// Делит фразу на части по «и», «плюс», запятым и точкам.
    /// «Кофе с молоком и сахаром» остаётся одной позицией: часть после «и» из одного слова
    /// присоединяется к предыдущей, если в ней есть «с».
    static func segments(_ text: String) -> [String] {
        // «0,2 кг» и «1.5 банана» — десятичные числа, не разделители.
        var t = " " + normalize(text).replacingOccurrences(of: #"(\d)[.,](\d)"#, with: "$1#$2", options: .regularExpression) + " "
        for separator in [",", ".", ";", " плюс ", " а также ", " потом "] {
            t = t.replacingOccurrences(of: separator, with: "|")
        }
        var result: [String] = []
        for chunk in t.split(separator: "|") {
            let parts = (" " + chunk + " ").components(separatedBy: " и ")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            var merged: [String] = []
            for part in parts {
                if let last = merged.last, (" " + last + " ").contains(" с "), !part.contains(" ") {
                    merged[merged.count - 1] = last + " и " + part
                } else {
                    merged.append(part)
                }
            }
            result += merged
        }
        return result.map { $0.replacingOccurrences(of: "#", with: ".") }
    }

    static func unit(for word: String) -> (Unit, multiplier: Double)? {
        switch word {
        case "г", "гр", "грамм", "грамма", "граммов", "мл", "миллилитров", "миллилитра": return (.grams, 1)
        case "кг", "килограмм", "килограмма", "кило", "литр", "литра", "л": return (.grams, 1000)
        default: break
        }
        let prefixes: [(String, Unit)] = [
            ("шт", .pieces), ("штук", .pieces), ("порци", .portion), ("тарелк", .portion), ("чашк", .cup), ("кружк", .cup),
            ("стакан", .glass), ("бутылк", .glass), ("кос", .bowl), ("касушк", .bowl), ("пиал", .piala),
            ("ложк", .spoon), ("кус", .slice), ("ломтик", .slice)
        ]
        for (prefix, unit) in prefixes where word.hasPrefix(prefix) {
            // «кос» — только сама «коса/косы/косу», не «костный».
            if prefix == "кос", !["коса", "косы", "косу", "косе"].contains(word) { continue }
            return (unit, 1)
        }
        return nil
    }

    /// Грубая основа слова для русских окончаний: «гречки» → «греч», «яйца» → «яйц».
    static func stem(_ word: String) -> String {
        switch word.count {
        case 6...: return String(word.prefix(word.count - 2))
        case 4...5: return String(word.prefix(word.count - 1))
        default: return word
        }
    }

    static func words(_ text: String) -> [String] {
        normalize(text).split { !$0.isLetter && $0 != "-" }.map(String.init)
    }

    /// Лучший продукт для слов фразы. nil — совпадений нет.
    static func bestFood(for queryWords: [String], in foods: [VoiceFoodRef]) -> VoiceFoodRef? {
        let query = queryWords.filter { $0.count >= 3 }.map(stem)
        guard !query.isEmpty else { return nil }
        var best: (food: VoiceFoodRef, score: Double)?
        for food in foods {
            let nameStems = words(food.name).filter { $0.count >= 3 }.map(stem)
            guard !nameStems.isEmpty else { continue }
            let matched = query.filter { q in nameStems.contains { $0.hasPrefix(q) || q.hasPrefix($0) } }.count
            guard matched > 0 else { continue }
            // Совпало больше слов фразы, меньше лишних слов в названии, первое слово названия важнее.
            var score = Double(matched) / Double(query.count) - 0.05 * Double(nameStems.count - matched)
            if let first = nameStems.first, query.contains(where: { first.hasPrefix($0) || $0.hasPrefix(first) }) { score += 0.2 }
            if food.name.contains("(примерно)") { score -= 0.01 }
            if best == nil || score > best!.score { best = (food, score) }
        }
        return best?.food
    }

    static func parse(_ text: String, foods: [VoiceFoodRef]) -> [VoiceFoodItem] {
        segments(text).compactMap { segment in
            var amount: Double?
            var unit: (Unit, multiplier: Double)?
            var rest: [String] = []
            let tokens = segment.split(separator: " ").map(String.init)
            for token in tokens {
                let clean = token.trimmingCharacters(in: .punctuationCharacters)
                if let number = Double(clean.replacingOccurrences(of: ",", with: ".")) {
                    amount = (amount ?? 0) + number
                    continue
                }
                // «150г», «2шт»
                if let digits = clean.range(of: #"^\d+([.,]\d+)?"#, options: .regularExpression) {
                    amount = Double(clean[digits].replacingOccurrences(of: ",", with: "."))
                    if let u = self.unit(for: String(clean[digits.upperBound...])) { unit = u }
                    continue
                }
                if let number = wordNumbers[clean], amount == nil || number >= 100 {
                    amount = number
                    continue
                }
                if unit == nil, let u = self.unit(for: clean) {
                    unit = u
                    continue
                }
                if !stopWords.contains(clean), !clean.isEmpty { rest.append(clean) }
            }
            guard !rest.isEmpty else { return nil }
            let food = bestFood(for: rest, in: foods)
            let (grams, title) = resolveGrams(amount: amount, unit: unit, food: food)
            return VoiceFoodItem(phrase: segment, foodName: food?.name, grams: grams, amountText: title)
        }
    }

    /// Граммы по количеству и единице. Без единицы: штуки для штучных продуктов, порция для блюд,
    /// граммы для чисел от 20, иначе порции.
    static func resolveGrams(amount: Double?, unit: (Unit, multiplier: Double)?, food: VoiceFoodRef?) -> (Double, String) {
        let piece = food?.gramsPerPiece.flatMap { $0 > 0 ? $0 : nil }
        let preset = food.flatMap { FoodPortions.preset(name: $0.name, category: $0.category, gramsPerPiece: $0.gramsPerPiece) }
        let count = amount ?? 1
        let resolved: Unit
        if let unit {
            resolved = unit.0
            if resolved == .grams {
                let grams = (count * unit.multiplier).rounded()
                return (grams, Unit.grams.title(grams))
            }
        } else if amount.map({ $0 >= 20 }) == true {
            return (count.rounded(), Unit.grams.title(count.rounded()))
        } else if piece != nil {
            resolved = .pieces
        } else if preset != nil {
            resolved = .portion
        } else if amount == nil {
            return (100, Unit.grams.title(100))
        } else {
            resolved = .portion
        }
        let one: Double
        switch resolved {
        case .pieces, .slice: one = piece ?? preset?.grams ?? resolved.defaultGrams
        default: one = preset?.grams ?? resolved.defaultGrams
        }
        return ((count * one).rounded(), resolved.title(count))
    }
}
