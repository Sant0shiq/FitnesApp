import Foundation
import SwiftData
import WidgetKit

/// Обновляет сводку для виджета, когда приложение уходит с экрана.
/// Только чтение базы; если App Group недоступна, ничего не происходит.
enum WidgetBridge {
    static func snapshot(meals: [MealEntry], water: [WaterEntry], goals: Goals, day: Date, now: Date = .now) -> WidgetSnapshot {
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: day)
        let eaten = meals.filter { $0.date >= start && $0.date < end }.reduce(NutritionValues.zero) { $0 + $1.nutrition }
        let drunk = water.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.milliliters }
        return WidgetSnapshot(
            day: start,
            kcal: eaten.kcal, kcalGoal: goals.calories,
            protein: eaten.protein, proteinGoal: goals.protein,
            fat: eaten.fat, fatGoal: goals.fat,
            carbs: eaten.carbs, carbsGoal: goals.carbs,
            waterMl: drunk, waterGoal: goals.waterMl,
            updatedAt: now
        )
    }

    @MainActor
    static func update(in context: ModelContext, now: Date = .now) {
        guard WidgetSnapshot.containerURL() != nil else { return }
        let start = DayRange.start(of: now)
        let end = DayRange.nextDayStart(after: now)
        do {
            let meals = try context.fetch(FetchDescriptor<MealEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
            let water = try context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))
            let settings = try context.fetch(FetchDescriptor<UserSettings>()).first
            let value = snapshot(meals: meals, water: water, goals: Goals(settings: settings), day: now, now: now)
            if value.save() {
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            // Виджет необязателен: ошибка чтения не должна мешать приложению.
        }
    }
}
