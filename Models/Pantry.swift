import Foundation
import SwiftData

/// Продукт, который есть дома («Дома есть»). Количество — в граммах (для жидкостей — в мл).
/// Продукт связан с базой только по названию: так удаление продукта из базы ничего не ломает.
@Model
final class PantryItem {
    var name: String = ""
    var grams: Double = 0
    var updatedAt: Date = Date.now

    init(name: String, grams: Double, updatedAt: Date = .now) {
        self.name = name
        self.grams = grams
        self.updatedAt = updatedAt
    }
}

/// Строка списка покупок. `fromMenu` — посчитана из меню на неделю (пересчитывается),
/// иначе добавлена вручную (не трогается при пересчёте).
@Model
final class ShoppingItem {
    var name: String = ""
    var grams: Double = 0
    var isBought: Bool = false
    var fromMenu: Bool = false
    var createdAt: Date = Date.now

    init(name: String, grams: Double, fromMenu: Bool, createdAt: Date = .now) {
        self.name = name
        self.grams = grams
        self.fromMenu = fromMenu
        self.createdAt = createdAt
    }
}
