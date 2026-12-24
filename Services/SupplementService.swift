import Foundation
import SwiftData

/// Действия с добавками и приёмами. Это журнал: приложение ничего не назначает,
/// подсказки под цель (SupplementCatalog) только предлагают добавить добавку в свой список.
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

    /// Добавить в «Мои добавки» или убрать оттуда. Убранная добавка не удаляется:
    /// её настройки и история приёма остаются, её можно вернуть из справочника.
    @discardableResult
    static func setActive(_ supplement: Supplement, _ isActive: Bool, in context: ModelContext) -> Bool {
        guard supplement.isActive != isActive else { return true }
        return DataStore.perform(
            context,
            action: isActive ? "add supplement to mine" : "remove supplement from mine",
            failure: isActive ? "Добавка не добавлена." : "Добавка не убрана."
        ) {
            supplement.isActive = isActive
        }
    }

    /// Своя добавка, которой нет в справочнике. Сразу попадает в «Мои добавки», в конец списка.
    /// nil — пустое название или доза, либо не сохранилось.
    @discardableResult
    static func addCustom(
        name: String,
        dose: String,
        unit: String,
        isDaily: Bool,
        timeOfDay: String = "",
        note: String = "",
        in context: ModelContext
    ) -> Supplement? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDose = dose.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanDose.isEmpty else { return nil }
        let existing = (try? context.fetch(FetchDescriptor<Supplement>())) ?? []
        let position = (existing.map(\.position).max() ?? -1) + 1
        let supplement = Supplement(
            key: SupplementCatalog.customKeyPrefix + UUID().uuidString.lowercased(),
            name: cleanName,
            dose: cleanDose,
            unit: unit,
            isDaily: isDaily,
            position: position,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            timeOfDay: timeOfDay.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let saved = DataStore.perform(context, action: "add custom supplement", failure: "Своя добавка не сохранена.") {
            context.insert(supplement)
        }
        return saved ? supplement : nil
    }
}
