import Foundation
import SwiftData

/// Блюдо из «Моего меню» и сколько раз его готовить за неделю (1 = всё блюдо целиком).
struct MenuSelection {
    let meal: Meal
    let portions: Double
}

/// Строка расчёта закупа.
struct ShoppingNeed: Equatable {
    let name: String
    let grams: Double
}

/// Недельный закуп: продукты блюд из меню минус то, что есть дома.
/// Продукты сопоставляются по названию без учёта регистра и пробелов по краям.
enum ShoppingPlanner {
    static let maxGrams = 100_000.0

    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Сколько каждого продукта нужно на выбранные блюда.
    static func needs(_ selections: [MenuSelection]) -> [ShoppingNeed] {
        var total: [String: Double] = [:]
        var names: [String: String] = [:]
        for selection in selections where selection.portions > 0 {
            for ingredient in selection.meal.ingredients where ingredient.grams > 0 {
                let name = ingredient.foodName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                let k = key(name)
                total[k, default: 0] += ingredient.grams * selection.portions
                if names[k] == nil { names[k] = name }
            }
        }
        return total.compactMap { k, grams in names[k].map { ShoppingNeed(name: $0, grams: grams) } }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    /// Чего не хватает: нужное минус запасы. Граммы округляются вверх.
    static func missing(_ needs: [ShoppingNeed], pantry: [PantryItem]) -> [ShoppingNeed] {
        var stock: [String: Double] = [:]
        for item in pantry { stock[key(item.name), default: 0] += max(0, item.grams) }
        return needs.compactMap { need in
            let lack = need.grams - (stock[key(need.name)] ?? 0)
            return lack > 0.5 ? ShoppingNeed(name: need.name, grams: lack.rounded(.up)) : nil
        }
    }

    // MARK: - Изменения в базе

    /// Пересчитывает список из меню: прежние некупленные строки из меню заменяются новыми.
    /// Строки, добавленные вручную, и уже купленное не трогаются.
    static func rebuild(from selections: [MenuSelection], in context: ModelContext, now: Date = .now) throws {
        let pantry = try context.fetch(FetchDescriptor<PantryItem>())
        try replaceMenuItems(with: missing(needs(selections), pantry: pantry), in: context, now: now)
    }

    /// Ставит в список новые строки «из меню» вместо прежних некупленных.
    static func replaceMenuItems(with lack: [ShoppingNeed], in context: ModelContext, now: Date = .now) throws {
        let items = try context.fetch(FetchDescriptor<ShoppingItem>())
        try DataStore.commit(context, action: "rebuild shopping list") {
            for item in items where item.fromMenu && !item.isBought {
                context.delete(item)
            }
            for need in lack {
                context.insert(ShoppingItem(name: need.name, grams: need.grams, fromMenu: true, createdAt: now))
            }
        }
    }

    /// Отметка «куплено»: количество переходит в «Дома есть». Снятие отметки возвращает как было.
    static func setBought(_ item: ShoppingItem, _ bought: Bool, in context: ModelContext, now: Date = .now) throws {
        guard item.isBought != bought else { return }
        let pantry = try context.fetch(FetchDescriptor<PantryItem>())
        try DataStore.commit(context, action: "toggle shopping item") {
            item.isBought = bought
            let existing = pantry.first { key($0.name) == key(item.name) }
            if bought {
                if let existing {
                    existing.grams = min(maxGrams, existing.grams + item.grams)
                    existing.updatedAt = now
                } else {
                    context.insert(PantryItem(name: item.name, grams: item.grams, updatedAt: now))
                }
            } else if let existing {
                existing.grams = max(0, existing.grams - item.grams)
                existing.updatedAt = now
                if existing.grams <= 0 { context.delete(existing) }
            }
        }
    }

    /// Ручная строка списка покупок.
    static func addManual(name: String, grams: Double, in context: ModelContext, now: Date = .now) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, grams > 0, grams <= maxGrams else { throw ShoppingError.invalid }
        try DataStore.commit(context, action: "add shopping item") {
            context.insert(ShoppingItem(name: name, grams: grams, fromMenu: false, createdAt: now))
        }
    }

    /// Убирает купленные строки из списка (запасы в «Дома есть» остаются).
    static func clearBought(in context: ModelContext) throws {
        let items = try context.fetch(FetchDescriptor<ShoppingItem>())
        try DataStore.commit(context, action: "clear bought") {
            for item in items where item.isBought { context.delete(item) }
        }
    }

    /// Задаёт запас продукта дома. 0 — продукт убирается из «Дома есть».
    static func setPantry(name: String, grams: Double, in context: ModelContext, now: Date = .now) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, grams >= 0, grams <= maxGrams else { throw ShoppingError.invalid }
        let pantry = try context.fetch(FetchDescriptor<PantryItem>())
        try DataStore.commit(context, action: "set pantry") {
            let matches = pantry.filter { key($0.name) == key(name) }
            if grams == 0 {
                matches.forEach { context.delete($0) }
            } else if let first = matches.first {
                first.grams = grams
                first.updatedAt = now
                matches.dropFirst().forEach { context.delete($0) }
            } else {
                context.insert(PantryItem(name: name, grams: grams, updatedAt: now))
            }
        }
    }

    /// «500 г» или «500 г · ≈ 8 шт», если у продукта известен вес штуки.
    static func amountText(grams: Double, gramsPerPiece: Double?) -> String {
        let base = "\(Fmt.compact(grams)) г"
        guard let piece = gramsPerPiece, piece > 0 else { return base }
        let pieces = (grams / piece).rounded(.up)
        return "\(base) · ≈ \(Fmt.compact(pieces)) шт"
    }
}

enum ShoppingError: LocalizedError {
    case invalid

    var errorDescription: String? { "Укажите название и количество от 1 г." }
}
