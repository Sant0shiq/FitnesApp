import Foundation
import Observation
import SwiftData

/// Быстрое добавление продукта из базы: вводятся только граммы, КБЖУ считается само.
@Observable
final class FoodPortionViewModel {
    /// Готовая кнопка количества: «100 г», «2 шт».
    struct QuickAmount: Identifiable, Hashable {
        let title: String
        let grams: Double
        var id: String { title }
    }

    let food: Food
    let day: Date
    var gramsText: String
    var mealType: MealType

    static let maxGrams = 5000.0

    init(food: Food, day: Date, mealType: MealType) {
        self.food = food
        self.day = day
        self.mealType = mealType
        // Подставляем количество: как в прошлый раз → 1 штука → обычная порция блюда → 100 г.
        let initial = food.lastGrams ?? food.gramsPerPiece ?? FoodPortions.preset(for: food)?.defaultGrams ?? 100
        gramsText = Fmt.compact(initial)
    }

    /// Граммы из поля ввода (nil, если введено что-то не то).
    var grams: Double? {
        guard let value = NumberParser.parse(gramsText), value > 0, value <= Self.maxGrams else { return nil }
        return value
    }

    /// КБЖУ для введённых граммов — пересчитывается при каждом изменении поля.
    var nutrition: NutritionValues {
        food.nutrition(forGrams: grams ?? 0)
    }

    var canSave: Bool { grams != nil }

    var showsError: Bool { !gramsText.isEmpty && grams == nil }

    /// Сколько это штук (для яиц, бананов и т.п.).
    var piecesHint: String? {
        guard let grams else { return nil }
        if let piece = food.gramsPerPiece, piece > 0 {
            return "≈ \(Fmt.compact(grams / piece)) шт"
        }
        // Готовое блюдо: сколько это порций или штук и какой вес принят за одну.
        guard let preset = FoodPortions.preset(for: food) else { return nil }
        let count = Fmt.compact(grams / preset.grams)
        switch preset.unit {
        case .piece: return "≈ \(count) шт (\(preset.unitDescription))"
        case .portion: return "≈ \(count) порц. (\(preset.unitDescription))"
        default: return "≈ \(count) (\(preset.unitDescription))"
        }
    }

    /// Пояснение для готовых блюд: значения приблизительные.
    var approximationNote: String? {
        FoodPortions.isApproximate(category: food.category) ? FoodPortions.approximationNote : nil
    }

    var quickAmounts: [QuickAmount] {
        // После штук и порций — «100 г»: всегда можно ввести и на вес.
        let byWeight = QuickAmount(title: "100 г", grams: 100)
        if let piece = food.gramsPerPiece, piece > 0 {
            return (1...4).map { count in
                QuickAmount(title: "\(count) шт", grams: piece * Double(count))
            } + [byWeight]
        }
        if let preset = FoodPortions.preset(for: food) {
            return preset.quickCounts.map { count in
                QuickAmount(title: preset.title(count: count), grams: preset.grams * count)
            } + [byWeight]
        }
        return [50, 100, 150, 200, 250, 300].map { value in
            QuickAmount(title: "\(Int(value)) г", grams: value)
        }
    }

    /// Мерка «по руке» (ладонь, кулак, горсть, палец), если она подходит продукту.
    var handAmount: HandAmount? {
        HandPortions.amount(name: food.name, category: food.category, gramsPerPiece: food.gramsPerPiece)
    }

    var handAmounts: [QuickAmount] {
        handAmount?.options().map { QuickAmount(title: "\($0.title) ≈ \(Fmt.compact($0.grams)) г", grams: $0.grams) } ?? []
    }

    func apply(_ amount: QuickAmount) {
        gramsText = Fmt.compact(amount.grams)
    }

    /// Добавляет запись в дневник. Возвращает true, если получилось.
    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard let grams else { return false }
        return DataStore.perform(context, action: "add meal entry", failure: "Запись о еде не добавлена.") {
            let entry = MealEntry(
                date: DayRange.entryDate(for: day),
                mealType: mealType,
                name: food.name,
                grams: grams,
                nutrition: food.nutrition(forGrams: grams)
            )
            context.insert(entry)
            food.lastUsedAt = .now
            food.lastGrams = grams
            try PantryConsumption.consume([ShoppingNeed(name: food.name, grams: grams)], in: context)
        }
    }
}
