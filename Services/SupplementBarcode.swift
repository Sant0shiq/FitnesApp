import Foundation
import SwiftData

/// Штрихкод банки протеина, гейнера и других добавок: название и состав с упаковки.
/// Ищет сначала в своих продуктах, потом в открытой базе Open Food Facts (только штрихкод).
/// Ничего не записывает сам: найденное подставляется в форму, сохраняет пользователь.
enum SupplementBarcode {
    /// Что подставить в форму добавки.
    struct Result: Equatable {
        let barcode: String
        let name: String
        /// Состав на 100 г.
        let per100g: NutritionValues
        /// true — продукт уже есть в «Моих продуктах» с этим штрихкодом.
        let isLocal: Bool
    }

    static func local(_ code: String, in context: ModelContext) -> Result? {
        guard let food = Barcode.localFood(code, in: context) else { return nil }
        return Result(
            barcode: code,
            name: food.name,
            per100g: NutritionValues(kcal: food.kcalPer100g, protein: food.proteinPer100g,
                                     fat: food.fatPer100g, carbs: food.carbsPer100g),
            isLocal: true
        )
    }

    static func result(from product: BarcodeProduct) -> Result {
        Result(barcode: product.barcode, name: product.displayName, per100g: product.nutrition, isLocal: false)
    }

    /// Доза в граммах, если её можно посчитать: «30» г → 30, «6–8» г → 7 (середина). Иначе nil.
    static func grams(dose: String, unit: String) -> Double? {
        guard unit == "г" else { return nil }
        let parts = dose
            .replacingOccurrences(of: ",", with: ".")
            .split(whereSeparator: { $0 == "–" || $0 == "-" || $0 == "—" })
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, parts.count <= 2, parts.allSatisfy({ $0 > 0 }) else { return nil }
        return parts.reduce(0, +) / Double(parts.count)
    }

    /// Заметка о составе: «На 30 г: белок 24 г, 117 ккал» или «На 100 г: белок 80 г, 390 ккал».
    static func compositionNote(_ per100g: NutritionValues, dose: String, unit: String) -> String {
        let grams = grams(dose: dose, unit: unit) ?? 100
        let factor = grams / 100
        var parts = ["белок \(format(per100g.protein * factor)) г"]
        if per100g.carbs > 0 { parts.append("углеводы \(format(per100g.carbs * factor)) г") }
        if per100g.fat > 0 { parts.append("жиры \(format(per100g.fat * factor)) г") }
        parts.append("\(Int((per100g.kcal * factor).rounded())) ккал")
        return "На \(format(grams)) г: " + parts.joined(separator: ", ")
    }

    /// Заменяет прошлую строку состава в заметке, остальной текст оставляет.
    static func noteReplacingComposition(_ note: String, with composition: String) -> String {
        let kept = note
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
            .filter { !$0.hasPrefix("На ") || !$0.contains("белок") }
        return (kept + [composition]).joined(separator: "\n")
    }

    /// Сохраняет найденную банку в «Мои продукты» со штрихкодом, чтобы порцию можно было
    /// записать в питание и чтобы повторный скан работал без интернета. Если уже есть — возвращает её.
    @discardableResult
    static func saveAsFood(_ result: Result, in context: ModelContext) -> Food? {
        if let food = Barcode.localFood(result.barcode, in: context) { return food }
        var saved: Food?
        let ok = DataStore.perform(context, action: "save supplement as food", failure: "Продукт не сохранён.") {
            let food = Food(
                name: result.name,
                category: "Мои продукты",
                kcalPer100g: result.per100g.kcal,
                proteinPer100g: result.per100g.protein,
                fatPer100g: result.per100g.fat,
                carbsPer100g: result.per100g.carbs,
                isCustom: true
            )
            food.barcode = result.barcode
            context.insert(food)
            saved = food
        }
        return ok ? saved : nil
    }

    private static func format(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded()
            ? String(Int(rounded))
            : String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
    }
}
