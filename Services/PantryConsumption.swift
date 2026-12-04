import Foundation
import SwiftData

/// Списание из «Дома есть», когда еда записывается в дневник.
/// Продукт ищется по названию так же, как в списке покупок (без учёта регистра и пробелов по краям).
/// Запас не уходит ниже нуля, а закончившийся продукт остаётся в списке с пометкой «закончилось»:
/// так видно, что его пора купить. Ничего не удаляется.
enum PantryConsumption {
    static let enabledKey = "pantry.autoConsume"

    /// Включено по умолчанию; выключается переключателем на вкладке «Дома есть».
    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Списывает съеденное. Вызывать внутри `DataStore.commit`/`perform`, чтобы запись и списание сохранились вместе.
    /// Возвращает, сколько граммов каждого продукта реально списано.
    @discardableResult
    static func consume(
        _ eaten: [ShoppingNeed],
        in context: ModelContext,
        enabled: Bool = isEnabled(),
        now: Date = .now
    ) throws -> [ShoppingNeed] {
        guard enabled else { return [] }
        let wanted = eaten.filter { $0.grams > 0 && !ShoppingPlanner.key($0.name).isEmpty }
        guard !wanted.isEmpty else { return [] }
        let pantry = try context.fetch(FetchDescriptor<PantryItem>())
        guard !pantry.isEmpty else { return [] }

        var result: [ShoppingNeed] = []
        for need in wanted {
            var left = need.grams
            for item in pantry where ShoppingPlanner.key(item.name) == ShoppingPlanner.key(need.name) && item.grams > 0 && left > 0 {
                let take = min(item.grams, left)
                item.grams = max(0, item.grams - take)
                item.updatedAt = now
                left -= take
            }
            let taken = need.grams - left
            if taken > 0 { result.append(ShoppingNeed(name: need.name, grams: taken)) }
        }
        return result
    }

    /// Состав блюда из «Моего меню» на заданное число порций.
    static func ingredients(of meal: Meal, portions: Double) -> [ShoppingNeed] {
        meal.ingredients
            .filter { !$0.isDeleted && $0.grams > 0 }
            .map { ShoppingNeed(name: $0.foodName, grams: $0.grams * portions) }
    }
}
