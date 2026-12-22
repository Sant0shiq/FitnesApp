import Foundation
import SwiftData

/// Действия с приёмами добавок. Это журнал: никаких рекомендаций и назначений.
enum SupplementService {
    /// Единицы для выбора в настройках и при приёме.
    static let units = ["г", "мг", "мкг", "МЕ", "мл", "порция", "капс.", "табл.", "шт"]

    /// Приёмы добавки за указанный день (по ключу, поэтому работает и после переименования).
    static func intakes(forKey key: String, on day: Date, in context: ModelContext) -> [SupplementIntake] {
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: day)
        let descriptor = FetchDescriptor<SupplementIntake>(
            predicate: #Predicate<SupplementIntake> { $0.supplementKey == key && $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\SupplementIntake.date)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Кнопка «Принял»: стандартная доза, текущее время.
    /// Если сегодня приём уже записан — ничего не делает (защита от случайного повторного нажатия).
    /// Возвращает true, если запись создана.
    @discardableResult
    static func markTaken(_ supplement: Supplement, in context: ModelContext, now: Date = .now) -> Bool {
        guard intakes(forKey: supplement.key, on: now, in: context).isEmpty else { return false }
        return addIntake(of: supplement, dose: supplement.dose, unit: supplement.unit, date: now, in: context)
    }

    /// Явное добавление приёма (в том числе второго и следующих за день). false — не сохранилось.
    @discardableResult
    static func addIntake(of supplement: Supplement, dose: String, unit: String, date: Date, in context: ModelContext) -> Bool {
        DataStore.perform(context, action: "add intake", failure: "Приём добавки не записан.") {
            let intake = SupplementIntake(snapshotOf: supplement, date: date, doseTaken: dose, unit: unit)
            context.insert(intake)
            intake.supplement = supplement
        }
    }

    /// Отменяет последний приём добавки за день.
    @discardableResult
    static func undoLastIntake(of supplement: Supplement, on day: Date, in context: ModelContext) -> Bool {
        guard let last = intakes(forKey: supplement.key, on: day, in: context).last else { return false }
        return DataStore.perform(context, action: "undo intake", failure: "Приём не отменён.") {
            context.delete(last)
        }
    }

    @discardableResult
    static func delete(_ intake: SupplementIntake, in context: ModelContext) -> Bool {
        DataStore.perform(context, action: "delete intake", failure: "Запись о приёме не удалена.") {
            context.delete(intake)
        }
    }
}
