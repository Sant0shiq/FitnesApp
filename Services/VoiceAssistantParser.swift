import Foundation

/// Одна команда из фразы голосового помощника. Ничего не записывает сама:
/// экран показывает список, в дневник попадает только то, что пользователь подтвердил.
enum VoiceCommand: Equatable {
    case food(VoiceFoodItem, mealType: MealType)
    case water(milliliters: Int, phrase: String)
    case weight(kilograms: Double, phrase: String)
    case sets(VoiceSetDraft)
    /// Не удалось понять или записать. hint — подсказка, что сделать.
    case unknown(phrase: String, hint: String)
}

/// Голосовой помощник: одна фраза — еда, вода, вес и подходы.
/// «На завтрак овсянка и банан, выпил 500 мл воды, вес 82,5, жим 80 на 8».
/// Без AI и интернета: делит фразу на части и отдаёт каждую своему разборщику.
enum VoiceAssistantParser {
    static let weightWords: Set<String> = ["вес", "вешу", "взвесился", "взвесилась", "весы"]
    static let waterWords: Set<String> = ["вода", "воды", "воду", "водички", "водичку", "водичка"]
    static let setWords = ["подход", "повтор", "раз"]
    static let noWorkoutHint = "Начните тренировку, чтобы записывать подходы голосом."

    /// - foods: база продуктов; exercises: упражнения начатой тренировки (пусто — тренировки нет);
    ///   current: упражнение, на котором пользователь сейчас; defaultMeal: приём пищи по времени.
    static func parse(
        _ text: String,
        foods: [VoiceFoodRef],
        exercises: [VoiceExerciseRef],
        current: VoiceExerciseRef? = nil,
        defaultMeal: MealType
    ) -> [VoiceCommand] {
        var result: [VoiceCommand] = []
        var meal = defaultMeal
        var lastExercise = current
        for segment in VoiceFoodParser.segments(text) {
            let words = VoiceFoodParser.words(segment)
            if let named = mealType(in: words) { meal = named }

            // «вес 80 на 8» во время тренировки — это подход, а не вес тела.
            let setPattern = !exercises.isEmpty && hasSetPattern(segment)
            if !setPattern, !Set(words).isDisjoint(with: weightWords) {
                if let kg = weight(in: segment) {
                    result.append(.weight(kilograms: kg, phrase: segment))
                } else {
                    result.append(.unknown(phrase: segment, hint: "Назовите вес от 30 до 300 кг, например «вес 82,5»."))
                }
                continue
            }
            if !Set(words).isDisjoint(with: waterWords) {
                if let ml = water(in: segment) {
                    result.append(.water(milliliters: ml, phrase: segment))
                } else {
                    result.append(.unknown(phrase: segment, hint: "Объём воды — от 1 до 5000 мл."))
                }
                continue
            }
            if looksLikeSets(segment, words: words, exercises: exercises) {
                if exercises.isEmpty {
                    result.append(.unknown(phrase: segment, hint: noWorkoutHint))
                    continue
                }
                let drafts = VoiceWorkoutParser.parse(segment, exercises: exercises, current: lastExercise)
                if !drafts.isEmpty {
                    for draft in drafts {
                        if let exercise = draft.exercise { lastExercise = exercise }
                        result.append(.sets(draft))
                    }
                    continue
                }
            }
            let items = VoiceFoodParser.parse(segment, foods: foods)
            if items.isEmpty {
                // Части вроде «на завтрак» без продуктов просто задают приём пищи.
                if mealType(in: words) == nil, words.contains(where: { $0.count >= 3 }) {
                    result.append(.unknown(phrase: segment, hint: "Не понял. Скажите продукт и количество, воду, вес или подход."))
                }
                continue
            }
            for item in items {
                if item.foodName == nil {
                    result.append(.unknown(phrase: item.phrase, hint: "Такого продукта нет в базе. Добавьте его в «Питание»."))
                } else {
                    result.append(.food(item, mealType: meal))
                }
            }
        }
        return result
    }

    /// «на завтрак», «в обед», «на ужин», «перекус».
    static func mealType(in words: [String]) -> MealType? {
        for word in words {
            if word.hasPrefix("завтрак") { return .breakfast }
            if word.hasPrefix("обед") { return .lunch }
            if word.hasPrefix("ужин") { return .dinner }
            if word.hasPrefix("перекус") { return .snack }
        }
        return nil
    }

    /// Первое число от 30 до 300: «вес 82.5», «вешу восемьдесят два».
    static func weight(in segment: String) -> Double? {
        let numbers = VoiceWorkoutParser.tokenize(segment).compactMap(\.number)
        return numbers.first { $0 >= WeightEditorViewModel.minWeight && $0 <= WeightEditorViewModel.maxWeight }
            .map { ($0 * 10).rounded() / 10 }
    }

    /// Миллилитры: «500 мл воды», «полтора литра воды», «два стакана воды», «бутылка воды».
    /// Число без единицы: до 10 — стаканы, от 30 — миллилитры. Без числа — один стакан.
    static func water(in segment: String) -> Int? {
        let words = segment.split(separator: " ").map { String($0).trimmingCharacters(in: .punctuationCharacters) }
        var count: Double?
        var unitMl: Double?
        for word in words {
            if word.hasPrefix("миллилитр") { unitMl = unitMl ?? 1; continue }
            if word.hasPrefix("литр") { unitMl = unitMl ?? 1000; continue }
            if let value = Double(word) ?? VoiceFoodParser.wordNumbers[word] {
                if count == nil { count = value }
                continue
            }
            if word.hasPrefix("бутылк") || word.hasPrefix("бутыл") { unitMl = unitMl ?? 500; continue }
            if let found = VoiceFoodParser.unit(for: word) {
                switch found.0 {
                case .grams: unitMl = unitMl ?? found.multiplier
                case .glass, .cup: unitMl = unitMl ?? 250
                default: break
                }
            }
        }
        let ml: Double
        if let count, let unitMl {
            ml = count * unitMl
        } else if let unitMl {
            // «мл воды» без числа — непонятно сколько.
            ml = unitMl == 1 ? 0 : unitMl
        } else if let count {
            ml = count <= 10 ? count * 250 : (count >= 30 ? count : 0)
        } else {
            ml = 250
        }
        let rounded = Int(ml.rounded())
        return WaterService.amountRange.contains(rounded) ? rounded : nil
    }

    /// Похоже на подходы: «подход», «повторов», «раз», «80 на 8» или название упражнения тренировки.
    static func looksLikeSets(_ segment: String, words: [String], exercises: [VoiceExerciseRef]) -> Bool {
        if words.contains(where: { word in setWords.contains { word.hasPrefix($0) } && !word.hasPrefix("разн") }) { return true }
        if hasSetPattern(segment) { return true }
        return VoiceWorkoutParser.bestExercise(for: words, in: exercises) != nil
    }

    /// «80 на 8», «80х8», «80 x 8».
    static func hasSetPattern(_ segment: String) -> Bool {
        segment.range(of: #"\d+(\.\d+)? на \d+"#, options: .regularExpression) != nil
            || segment.range(of: #"\d+\s?[xх×]\s?\d+"#, options: .regularExpression) != nil
    }

    /// Текст строки подтверждения.
    static func title(_ command: VoiceCommand) -> String {
        switch command {
        case .food(let item, _): return item.foodName ?? item.phrase
        case .water: return "Вода"
        case .weight: return "Вес"
        case .sets(let draft): return draft.exercise?.name ?? "Упражнение не найдено"
        case .unknown(let phrase, _): return "«\(phrase)»"
        }
    }

    static func detail(_ command: VoiceCommand) -> String {
        switch command {
        case .food(let item, let meal): return "\(meal.title) · \(item.amountText) · \(Fmt.compact(item.grams)) г"
        case .water(let ml, _): return "\(Fmt.int(ml)) мл"
        case .weight(let kg, _): return Fmt.kg(kg)
        case .sets(let draft): return VoiceWorkoutParser.summary(draft)
        case .unknown(_, let hint): return hint
        }
    }

    /// Можно ли записать команду (непонятые и подходы без упражнения — нельзя).
    static func isSaveable(_ command: VoiceCommand) -> Bool {
        switch command {
        case .food(let item, _): return item.foodName != nil && item.grams > 0
        case .water, .weight: return true
        case .sets(let draft): return draft.exercise != nil
        case .unknown: return false
        }
    }
}
