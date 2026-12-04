import Foundation
import Observation
import SwiftData

/// Ручной ввод еды и редактирование записи дневника.
@Observable
final class MealEntryFormViewModel {
    /// Как указаны калории и БЖУ в полях.
    enum ValuesBasis: String, CaseIterable, Identifiable {
        case per100g
        case portion

        var id: String { rawValue }

        var title: String {
            switch self {
            case .per100g: return "на 100 г"
            case .portion: return "на порцию"
            }
        }
    }

    var name: String
    var gramsText: String
    var kcalText: String
    var proteinText: String
    var fatText: String
    var carbsText: String
    var mealType: MealType
    var basis: ValuesBasis
    var saveToBase: Bool = false

    /// Запись, которую редактируем. nil — новая запись.
    let editingEntry: MealEntry?
    /// День, в который добавляется новая запись.
    let day: Date

    /// Новая запись вручную.
    init(day: Date, mealType: MealType, name: String = "") {
        editingEntry = nil
        self.day = day
        self.mealType = mealType
        self.name = name
        gramsText = "100"
        kcalText = ""
        proteinText = ""
        fatText = ""
        carbsText = ""
        // Обычно цифры берутся с упаковки, а там они на 100 г.
        basis = .per100g
    }

    /// Новая запись с заполненными значениями на 100 г (например, оценка AI).
    init(day: Date, mealType: MealType, name: String, grams: Double, per100g: NutritionValues) {
        editingEntry = nil
        self.day = day
        self.mealType = mealType
        self.name = name
        gramsText = Fmt.compact(grams)
        kcalText = Fmt.compact(per100g.kcal)
        proteinText = Fmt.compact(per100g.protein)
        fatText = Fmt.compact(per100g.fat)
        carbsText = Fmt.compact(per100g.carbs)
        basis = .per100g
    }

    /// Редактирование существующей записи. Значения показываются «на 100 г»,
    /// чтобы при изменении граммов КБЖУ пересчитывались автоматически.
    init(entry: MealEntry) {
        editingEntry = entry
        day = entry.date
        mealType = entry.mealType
        name = entry.name
        gramsText = Fmt.compact(entry.grams)
        if entry.grams > 0 {
            let per100 = entry.nutrition.scaled(by: 100 / entry.grams)
            kcalText = Fmt.compact(per100.kcal)
            proteinText = Fmt.compact(per100.protein)
            fatText = Fmt.compact(per100.fat)
            carbsText = Fmt.compact(per100.carbs)
            basis = .per100g
        } else {
            kcalText = Fmt.compact(entry.kcal)
            proteinText = Fmt.compact(entry.protein)
            fatText = Fmt.compact(entry.fat)
            carbsText = Fmt.compact(entry.carbs)
            basis = .portion
        }
    }

    var isEditing: Bool { editingEntry != nil }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var grams: Double? {
        guard let value = NumberParser.parse(gramsText), value > 0, value <= 5000 else { return nil }
        return value
    }

    /// Значения ровно в том виде, как введены в поля.
    private var enteredValues: NutritionValues? {
        guard let kcal = NumberParser.parse(kcalText), kcal >= 0,
              let protein = NumberParser.parseOrZero(proteinText), protein >= 0,
              let fat = NumberParser.parseOrZero(fatText), fat >= 0,
              let carbs = NumberParser.parseOrZero(carbsText), carbs >= 0
        else { return nil }
        return NutritionValues(kcal: kcal, protein: protein, fat: fat, carbs: carbs)
    }

    /// Итог для порции — то, что попадёт в дневник.
    var totals: NutritionValues? {
        guard let grams, let values = enteredValues else { return nil }
        return basis == .portion ? values : values.scaled(by: grams / 100)
    }

    /// Значения на 100 г — для сохранения в «Мои продукты».
    private var per100: NutritionValues? {
        guard let grams, let values = enteredValues else { return nil }
        return basis == .per100g ? values : values.scaled(by: 100 / grams)
    }

    var canSave: Bool { !trimmedName.isEmpty && totals != nil }

    /// Подсказка, чего не хватает для сохранения.
    var missingHint: String? {
        if trimmedName.isEmpty { return "Введи название" }
        if grams == nil { return "Введи количество граммов (больше 0)" }
        if NumberParser.parse(kcalText) == nil { return "Введи калории" }
        if enteredValues == nil { return "Проверь белки, жиры и углеводы — нужны числа" }
        return nil
    }

    /// Пересчитать числа в полях при переключении «на 100 г» ↔ «на порцию»,
    /// чтобы итог не изменился.
    func convert(from old: ValuesBasis, to new: ValuesBasis) {
        guard old != new, let grams else { return }
        let factor = new == .portion ? grams / 100 : 100 / grams
        kcalText = scaled(kcalText, by: factor)
        proteinText = scaled(proteinText, by: factor)
        fatText = scaled(fatText, by: factor)
        carbsText = scaled(carbsText, by: factor)
    }

    private func scaled(_ text: String, by factor: Double) -> String {
        guard let value = NumberParser.parse(text) else { return text }
        return Fmt.compact(value * factor)
    }

    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard canSave, let grams, let totals else { return false }

        return DataStore.perform(context, action: "save meal entry", failure: "Запись о еде не сохранена.") {
            if let entry = editingEntry {
                entry.name = trimmedName
                entry.grams = grams
                entry.kcal = totals.kcal
                entry.protein = totals.protein
                entry.fat = totals.fat
                entry.carbs = totals.carbs
                entry.mealType = mealType
            } else {
                context.insert(MealEntry(
                    date: DayRange.entryDate(for: day),
                    mealType: mealType,
                    name: trimmedName,
                    grams: grams,
                    nutrition: totals
                ))
                try PantryConsumption.consume([ShoppingNeed(name: trimmedName, grams: grams)], in: context)
                if saveToBase, let per100 {
                    let food = Food(
                        name: trimmedName,
                        category: "Мои продукты",
                        kcalPer100g: per100.kcal,
                        proteinPer100g: per100.protein,
                        fatPer100g: per100.fat,
                        carbsPer100g: per100.carbs,
                        isCustom: true
                    )
                    food.lastUsedAt = .now
                    food.lastGrams = grams
                    context.insert(food)
                }
            }
        }
    }

    @discardableResult
    func delete(in context: ModelContext) -> Bool {
        guard let entry = editingEntry else { return false }
        return DataStore.perform(context, action: "delete meal entry", failure: "Запись о еде не удалена.") {
            context.delete(entry)
        }
    }
}
