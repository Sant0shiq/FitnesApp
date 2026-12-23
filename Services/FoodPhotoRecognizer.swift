import Foundation
import UIKit
import Vision

/// Что Vision увидел на фото: английская метка из таксономии Apple и уверенность 0…1.
struct PhotoLabel: Equatable {
    let identifier: String
    let confidence: Double
}

/// Распознавание еды на фото прямо на iPhone (Apple Vision, без интернета и без платных сервисов).
/// Фото не сохраняется и никуда не отправляется. Vision знает только общие категории
/// («pizza», «banana», «soup»), поэтому результат — подсказка: пользователь сам выбирает вариант,
/// а калории считаются по выбранному продукту из базы и введённому весу.
enum FoodPhotoRecognizer {
    /// Метки с уверенностью ниже этой не учитываются.
    static let minimumConfidence = 0.05
    /// Сколько вариантов показывать.
    static let maxCandidates = 10

    /// Английская метка Vision → слова для поиска в названиях продуктов базы.
    /// Ключ сравнивается с меткой целиком или с её отдельными словами («french_fries» → «fries»).
    static let searchTerms: [String: [String]] = [
        "pizza": ["Пицца"],
        "hamburger": ["Бургер"], "cheeseburger": ["Бургер"], "burger": ["Бургер"],
        "hotdog": ["Хот-дог", "Сосиски"], "hot dog": ["Хот-дог", "Сосиски"], "sausage": ["Сосиски", "Колбаса"],
        "sandwich": ["Шаурма", "Бургер"], "wrap": ["Шаурма", "Лаваш"], "burrito": ["Шаурма"],
        "fries": ["Картофель фри", "Картофель жареный"], "potato": ["Картофель", "Картофельное пюре"],
        "chocolate": ["Сникерс", "Марс", "Твикс", "Баунти", "KitKat", "Шоколад"],
        "candy": ["Сникерс", "Марс", "Твикс", "Баунти", "KitKat", "M&M's"],
        "dessert": ["Мороженое", "Чак-чак", "Халва", "Пряник", "Вафли"],
        "cookie": ["Печенье", "Пряник"], "biscuit": ["Печенье"], "wafer": ["Вафли"],
        "cake": ["Пряник", "Чак-чак"], "pastry": ["Самса", "Круассан"], "croissant": ["Круассан"],
        "ice cream": ["Мороженое"], "icecream": ["Мороженое"],
        "pancake": ["Блины", "Сырники"], "crepe": ["Блины"],
        "bread": ["Лепёшка", "Хлеб", "Батон", "Лаваш"], "flatbread": ["Лепёшка", "Лаваш"],
        "rice": ["Плов узбекский", "Плов", "Рис"], "pilaf": ["Плов"], "risotto": ["Плов", "Рис"],
        "soup": ["Шурпа", "Мастава", "Лагман", "Борщ", "Суп"], "stew": ["Димлама", "Курица тушёная", "Шурпа"],
        "noodle": ["Лагман", "Макароны", "Суп куриный с лапшой"], "pasta": ["Макароны", "Лагман"], "spaghetti": ["Макароны"],
        "dumpling": ["Манты", "Пельмени", "Чучвара", "Хоним"],
        "meat": ["Шашлык", "Казан-кабоб", "Котлеты", "Говядина"], "steak": ["Говядина", "Шашлык"],
        "barbecue": ["Шашлык"], "kebab": ["Шашлык", "Шаурма"], "skewer": ["Шашлык"],
        "chicken": ["Шашлык куриный", "Курица", "Куриная грудка", "Наггетсы"], "nugget": ["Наггетсы"],
        "fish": ["Рыба", "Лосось", "Тунец"], "salmon": ["Лосось"], "sushi": ["Лосось", "Рис"], "shrimp": ["Креветки"],
        "egg": ["Яичница", "Омлет", "Яйцо"], "omelet": ["Омлет", "Яичница"], "omelette": ["Омлет", "Яичница"],
        "salad": ["Салат", "Овощи свежие"],
        "banana": ["Банан"], "apple": ["Яблоко"], "orange": ["Апельсин", "Мандарин"], "citrus": ["Апельсин", "Мандарин"],
        "tangerine": ["Мандарин"], "pear": ["Груша"], "peach": ["Персик"], "persimmon": ["Хурма"],
        "pomegranate": ["Гранат"], "grape": ["Виноград", "Изюм"], "watermelon": ["Арбуз"], "melon": ["Дыня", "Арбуз"],
        "strawberry": ["Клубника"], "berry": ["Клубника", "Виноград"], "avocado": ["Авокадо"],
        "fruit": ["Яблоко", "Банан", "Апельсин", "Груша"], "dried fruit": ["Курага", "Изюм", "Финики"], "date": ["Финики"],
        "vegetable": ["Овощи свежие", "Огурец", "Помидор"], "tomato": ["Помидор"], "cucumber": ["Огурец"],
        "carrot": ["Морковь"], "cabbage": ["Капуста"], "pepper": ["Перец болгарский"], "onion": ["Лук"],
        "nut": ["Арахис", "Миндаль", "Фисташки", "Орехи грецкие"], "peanut": ["Арахис", "Арахисовая паста"],
        "almond": ["Миндаль"], "pistachio": ["Фисташки"], "walnut": ["Орехи грецкие"], "seed": ["Семечки"],
        "chips": ["Чипсы"], "crisps": ["Чипсы"], "snack": ["Чипсы", "Протеиновый батончик", "Сникерс"],
        "coffee": ["Латте", "Капучино"], "latte": ["Латте"], "cappuccino": ["Капучино"], "tea": ["Чай"],
        "soda": ["Кока-кола", "Энергетик"], "cola": ["Кока-кола"], "soft drink": ["Кока-кола"],
        "juice": ["Сок"], "beer": ["Пиво", "Квас"], "milk": ["Молоко", "Кефир", "Катык"],
        "yogurt": ["Йогурт", "Катык", "Сузьма"], "cheese": ["Сыр", "Брынза", "Творог"], "honey": ["Мёд"],
        "oatmeal": ["Овсяные хлопья"], "porridge": ["Овсяные хлопья", "Гречка", "Рис"], "cereal": ["Овсяные хлопья"]
    ]

    // MARK: - Подбор вариантов (чистая логика, проверяется тестами)

    /// Варианты из базы для меток Vision, лучшие первыми. Продукт выше, если его нашла метка
    /// с большей уверенностью и если он раньше в списке слов этой метки. Без повторов.
    static func candidates(for labels: [PhotoLabel], in foods: [Food]) -> [Food] {
        var score: [ObjectIdentifier: Double] = [:]
        var order: [Food] = []

        for label in labels where label.confidence >= minimumConfidence {
            for (rank, term) in terms(for: label.identifier).enumerated() {
                let weight = label.confidence / Double(rank + 1)
                for food in bestMatches(for: term, in: foods) {
                    let id = ObjectIdentifier(food)
                    if score[id] == nil { order.append(food) }
                    score[id] = max(score[id] ?? 0, weight)
                }
            }
        }

        return order
            .enumerated()
            .sorted { lhs, rhs in
                let a = score[ObjectIdentifier(lhs.element)] ?? 0
                let b = score[ObjectIdentifier(rhs.element)] ?? 0
                return a != b ? a > b : lhs.offset < rhs.offset
            }
            .prefix(maxCandidates)
            .map(\.element)
    }

    /// Сколько продуктов берётся на одно слово поиска: иначе одно слово («Плов») займёт весь список.
    static let perTermLimit = 3

    /// Продукты, в названии которых есть слово: сначала те, что с него начинаются, затем короткие названия.
    static func bestMatches(for term: String, in foods: [Food]) -> [Food] {
        let lowered = term.lowercased()
        return foods.enumerated()
            .filter { $0.element.name.localizedCaseInsensitiveContains(term) }
            .sorted { lhs, rhs in
                let a = lhs.element.name.lowercased().hasPrefix(lowered)
                let b = rhs.element.name.lowercased().hasPrefix(lowered)
                if a != b { return a }
                if lhs.element.name.count != rhs.element.name.count { return lhs.element.name.count < rhs.element.name.count }
                return lhs.offset < rhs.offset
            }
            .prefix(perTermLimit)
            .map(\.element)
    }

    /// Слова поиска для метки: сначала точное совпадение, затем по отдельным словам метки.
    static func terms(for identifier: String) -> [String] {
        let normalized = identifier.lowercased().replacingOccurrences(of: "_", with: " ")
        var result: [String] = searchTerms[normalized] ?? []
        for word in normalized.split(separator: " ").map(String.init) {
            let singular = word.hasSuffix("es") && searchTerms[String(word.dropLast(2))] != nil
                ? String(word.dropLast(2))
                : (word.hasSuffix("s") ? String(word.dropLast()) : word)
            for key in [word, singular] {
                for term in searchTerms[key] ?? [] where !result.contains(term) {
                    result.append(term)
                }
            }
        }
        return result
    }

    // MARK: - Vision

    /// Метки Vision для фото, лучшие первыми. Выполняется вне главного потока.
    static func labels(for imageData: Data) async throws -> [PhotoLabel] {
        try await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: imageData), let cgImage = image.cgImage else {
                throw ProgressPhotoError.notAnImage
            }
            let request = VNClassifyImageRequest()
            let handler = VNImageRequestHandler(
                cgImage: cgImage,
                orientation: CGImagePropertyOrientation(image.imageOrientation),
                options: [:]
            )
            try handler.perform([request])
            let observations = request.results ?? []
            return observations
                .filter { Double($0.confidence) >= FoodPhotoRecognizer.minimumConfidence }
                .sorted { $0.confidence > $1.confidence }
                .prefix(30)
                .map { PhotoLabel(identifier: $0.identifier, confidence: Double($0.confidence)) }
        }.value
    }
}

extension CGImagePropertyOrientation {
    /// Ориентация UIKit → ориентация для Vision (фото с камеры часто «лежат на боку»).
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
