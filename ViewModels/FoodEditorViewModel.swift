import Foundation
import Observation
import SwiftData

/// Создание своего продукта или правка продукта из базы. Значения — на 100 г.
@Observable
final class FoodEditorViewModel {
    var name: String
    var kcalText: String
    var proteinText: String
    var fatText: String
    var carbsText: String
    /// Вес одной штуки, г (необязательно).
    var pieceText: String

    /// Штрихкод упаковки (если продукт добавляется сканером).
    let barcode: String?

    let editingFood: Food?

    init(food: Food?) {
        editingFood = food
        barcode = food?.barcode
        name = food?.name ?? ""
        kcalText = food.map { Fmt.compact($0.kcalPer100g) } ?? ""
        proteinText = food.map { Fmt.compact($0.proteinPer100g) } ?? ""
        fatText = food.map { Fmt.compact($0.fatPer100g) } ?? ""
        carbsText = food.map { Fmt.compact($0.carbsPer100g) } ?? ""
        pieceText = food?.gramsPerPiece.map { Fmt.compact($0) } ?? ""
    }

    /// Новый продукт по штрихкоду: значения из Open Food Facts (если нашлись) для проверки перед сохранением.
    init(barcode: String, product: BarcodeProduct?) {
        editingFood = nil
        self.barcode = barcode
        name = product?.displayName ?? ""
        kcalText = product.map { Fmt.compact($0.nutrition.kcal.rounded()) } ?? ""
        proteinText = product.map { Fmt.compact($0.nutrition.protein) } ?? ""
        fatText = product.map { Fmt.compact($0.nutrition.fat) } ?? ""
        carbsText = product.map { Fmt.compact($0.nutrition.carbs) } ?? ""
        pieceText = ""
    }

    var isEditing: Bool { editingFood != nil }

    /// Название встроенного продукта менять нельзя: по нему база проверяет,
    /// какие продукты уже добавлены.
    var canRename: Bool { editingFood?.isCustom ?? true }

    /// Удалять можно только свои продукты.
    var canDelete: Bool { editingFood?.isCustom == true }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var values: NutritionValues? {
        guard let kcal = NumberParser.parse(kcalText), kcal >= 0, kcal <= 950,
              let protein = NumberParser.parseOrZero(proteinText), protein >= 0, protein <= 100,
              let fat = NumberParser.parseOrZero(fatText), fat >= 0, fat <= 100,
              let carbs = NumberParser.parseOrZero(carbsText), carbs >= 0, carbs <= 100
        else { return nil }
        return NutritionValues(kcal: kcal, protein: protein, fat: fat, carbs: carbs)
    }

    /// Вес штуки: пусто → nil; иначе число больше 0.
    private var piece: Double?? {
        let trimmed = pieceText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .some(nil) }
        guard let value = NumberParser.parse(trimmed), value > 0, value <= 2000 else { return nil }
        return .some(value)
    }

    var canSave: Bool { !trimmedName.isEmpty && values != nil && piece != nil }

    var missingHint: String? {
        if trimmedName.isEmpty { return "Введи название" }
        if values == nil { return "Проверь значения: калории до 950, белки/жиры/углеводы до 100 г на 100 г продукта" }
        if piece == nil { return "Вес одной штуки — число больше 0 или пусто" }
        return nil
    }

    /// Калории по формуле Б×4 + Ж×9 + У×4. Если сильно расходятся с введёнными — показываем подсказку.
    var kcalCheckHint: String? {
        guard let values else { return nil }
        let calculated = values.protein * 4 + values.fat * 9 + values.carbs * 4
        guard calculated > 0, values.kcal > 0 else { return nil }
        let difference = abs(calculated - values.kcal) / values.kcal
        guard difference > 0.2 else { return nil }
        return "По БЖУ получается ≈ \(Fmt.int(calculated)) ккал. Проверь, нет ли опечатки."
    }

    /// Сохранённый новый продукт (для перехода к вводу граммов после сканирования).
    private(set) var savedFood: Food?

    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard canSave, let values, let piece else { return false }
        return DataStore.perform(context, action: "save food", failure: "Продукт не сохранён.") {
            if let food = editingFood {
                if canRename { food.name = trimmedName }
                food.kcalPer100g = values.kcal
                food.proteinPer100g = values.protein
                food.fatPer100g = values.fat
                food.carbsPer100g = values.carbs
                food.gramsPerPiece = piece
            } else {
                let food = Food(
                    name: trimmedName,
                    category: "Мои продукты",
                    kcalPer100g: values.kcal,
                    proteinPer100g: values.protein,
                    fatPer100g: values.fat,
                    carbsPer100g: values.carbs,
                    gramsPerPiece: piece,
                    isCustom: true
                )
                food.barcode = barcode
                context.insert(food)
                savedFood = food
            }
        }
    }

    @discardableResult
    func delete(in context: ModelContext) -> Bool {
        guard let food = editingFood, food.isCustom else { return false }
        return DataStore.perform(context, action: "delete food", failure: "Продукт не удалён.") {
            context.delete(food)
        }
    }
}
