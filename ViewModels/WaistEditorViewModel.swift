import Foundation
import Observation
import SwiftData

/// Логика формы «Добавить / изменить замер талии».
/// Правило: одна запись в день. Если за выбранный день уже есть другая запись,
/// экран спрашивает, заменить ли её значение (см. `sameDayEntry` и `save(replacing:)`).
@Observable
final class WaistEditorViewModel {
    var centimetersText: String
    var date: Date
    var note: String

    /// Запись, которую редактируем. nil — создаём новую.
    let editingEntry: WaistEntry?

    static let minValue = 40.0
    static let maxValue = 250.0

    init(entry: WaistEntry?, lastValue: Double?) {
        editingEntry = entry
        if let entry {
            centimetersText = Fmt.number(entry.centimeters)
            date = entry.date
            note = entry.note
        } else {
            // Подставляем прошлый замер: обычно меняются только последние цифры.
            centimetersText = lastValue.map { Fmt.number($0) } ?? ""
            date = .now
            note = ""
        }
    }

    var isEditing: Bool { editingEntry != nil }

    var parsedValue: Double? {
        guard let value = NumberParser.parse(centimetersText),
              value >= Self.minValue, value <= Self.maxValue else { return nil }
        return (value * 10).rounded() / 10
    }

    var canSave: Bool { parsedValue != nil }

    var showsError: Bool { !centimetersText.isEmpty && parsedValue == nil }

    /// Кнопки −1 / −0,5 / +0,5 / +1.
    func adjust(by delta: Double) {
        guard let base = parsedValue else { return }
        let newValue = ((base + delta) * 10).rounded() / 10
        centimetersText = Fmt.number(min(Self.maxValue, max(Self.minValue, newValue)))
    }

    /// Другая запись за тот же день (не та, что редактируется), если она есть.
    func sameDayEntry(in context: ModelContext) -> WaistEntry? {
        let start = DayRange.start(of: date)
        let end = DayRange.nextDayStart(after: date)
        let descriptor = FetchDescriptor<WaistEntry>(
            predicate: #Predicate<WaistEntry> { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\WaistEntry.date, order: .reverse)]
        )
        let found = (try? context.fetch(descriptor)) ?? []
        let editingID = editingEntry?.persistentModelID
        return found.first { $0.persistentModelID != editingID }
    }

    /// Сохраняет замер.
    /// - existing: запись за тот же день, значение которой нужно заменить (после подтверждения).
    ///   Если редактировалась другая запись и её перенесли на этот день, она удаляется,
    ///   чтобы в дне осталась одна запись.
    @discardableResult
    func save(in context: ModelContext, replacing existing: WaistEntry? = nil) -> Bool {
        guard let value = parsedValue else { return false }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        return DataStore.perform(context, action: "save waist", failure: "Замер талии не сохранён.") {
            if let existing {
                existing.centimeters = value
                existing.date = date
                if !cleanNote.isEmpty {
                    existing.note = cleanNote
                }
                if let editingEntry, editingEntry.persistentModelID != existing.persistentModelID {
                    context.delete(editingEntry)
                }
            } else if let entry = editingEntry {
                entry.centimeters = value
                entry.date = date
                entry.note = cleanNote
            } else {
                context.insert(WaistEntry(date: date, centimeters: value, note: cleanNote))
            }
        }
    }

    @discardableResult
    func delete(in context: ModelContext) -> Bool {
        guard let entry = editingEntry else { return false }
        return DataStore.perform(context, action: "delete waist", failure: "Замер талии не удалён.") {
            context.delete(entry)
        }
    }
}
