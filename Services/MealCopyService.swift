import Foundation
import SwiftData

/// Что можно повторить в выбранный день: записи приёма пищи (или всего дня) из прошлого дня.
struct MealRepeatSuggestion: Equatable {
    /// День, из которого копируются записи.
    let sourceDay: Date
    let itemsCount: Int
    let kcal: Double
}

/// «Повторить приём пищи»: копирует записи дневника из прошлого дня.
/// Создаются новые записи с теми же названием, весом и КБЖУ; исходные записи не меняются.
/// Схема данных не меняется.
enum MealCopyService {
    /// Насколько далеко назад искать день с записями.
    static let lookbackDays = 14

    /// Ближайший прошлый день (до `day`), в котором есть записи этого приёма пищи.
    /// `mealType == nil` — любой приём (для «повторить весь день»).
    static func suggestion(
        for mealType: MealType?,
        before day: Date,
        in context: ModelContext
    ) throws -> MealRepeatSuggestion? {
        let end = DayRange.start(of: day)
        let start = DayRange.shift(end, byDays: -lookbackDays)
        let descriptor = FetchDescriptor<MealEntry>(
            predicate: #Predicate<MealEntry> { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\MealEntry.date, order: .reverse)]
        )
        let recent = try context.fetch(descriptor).filter { mealType == nil || $0.mealType == mealType }
        guard let latest = recent.first else { return nil }

        let sourceDay = DayRange.start(of: latest.date)
        let items = recent.filter { DayRange.start(of: $0.date) == sourceDay }
        return MealRepeatSuggestion(sourceDay: sourceDay, itemsCount: items.count, kcal: items.reduce(0) { $0 + $1.kcal })
    }

    /// Копирует записи из `sourceDay` в `day`. `mealType == nil` — весь день, каждая запись
    /// остаётся в своём приёме пищи. Возвращает число новых записей.
    @discardableResult
    static func copy(
        _ mealType: MealType?,
        from sourceDay: Date,
        to day: Date,
        in context: ModelContext,
        now: Date = .now
    ) throws -> Int {
        let start = DayRange.start(of: sourceDay)
        let end = DayRange.nextDayStart(after: sourceDay)
        guard start != DayRange.start(of: day) else { return 0 }
        let descriptor = FetchDescriptor<MealEntry>(
            predicate: #Predicate<MealEntry> { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\MealEntry.date)]
        )
        let source = try context.fetch(descriptor).filter { mealType == nil || $0.mealType == mealType }
        guard !source.isEmpty else { return 0 }

        let date = DayRange.entryDate(for: day, now: now)
        return try DataStore.commit(context, action: "repeat meal") {
            for item in source {
                context.insert(MealEntry(
                    date: date,
                    mealType: item.mealType,
                    name: item.name,
                    grams: item.grams,
                    nutrition: item.nutrition
                ))
            }
            try PantryConsumption.consume(source.map { ShoppingNeed(name: $0.name, grams: $0.grams) }, in: context)
            return source.count
        }
    }

    /// «Вчера», «Понедельник» или «12 нояб.» для подписи кнопки.
    static func title(for sourceDay: Date, relativeTo day: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: DayRange.start(of: sourceDay), to: DayRange.start(of: day)).day ?? 0
        if days == 1 { return DayRange.isToday(day) ? "вчера" : "предыдущий день" }
        if days < 7 { return sourceDay.formatted(.dateTime.weekday(.wide)) }
        return Fmt.shortDate(sourceDay)
    }
}
