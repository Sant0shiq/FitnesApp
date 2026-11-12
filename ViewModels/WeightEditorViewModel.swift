import Foundation
import Observation
import SwiftData

/// Логика формы «Добавить / изменить вес».
@Observable
final class WeightEditorViewModel {
    var weightText: String
    var date: Date
    var note: String

    /// Запись, которую редактируем. nil — создаём новую.
    let editingEntry: WeightEntry?

    static let minWeight = 30.0
    static let maxWeight = 300.0

    init(entry: WeightEntry?, lastWeight: Double?) {
        editingEntry = entry
        if let entry {
            weightText = Fmt.number(entry.weight)
            date = entry.date
            note = entry.note
        } else {
            // Подставляем прошлый вес: обычно нужно поправить только последние цифры.
            weightText = lastWeight.map { Fmt.number($0) } ?? ""
            date = .now
            note = ""
        }
    }

    var isEditing: Bool { editingEntry != nil }

    /// Вес из текстового поля. Понимает и запятую, и точку: «110,2» и «110.2».
    var parsedWeight: Double? {
        let normalized = weightText
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: " ", with: "")
        guard let value = Double(normalized),
              value >= Self.minWeight, value <= Self.maxWeight else { return nil }
        return value
    }

    var canSave: Bool { parsedWeight != nil }

    /// Показывать ли подсказку об ошибке ввода.
    var showsError: Bool { !weightText.isEmpty && parsedWeight == nil }

    /// Кнопки −0,1 / +0,1 и т.д.
    func adjust(by delta: Double) {
        let base = parsedWeight ?? 0
        guard base > 0 else { return }
        let newValue = ((base + delta) * 10).rounded() / 10
        let clamped = min(Self.maxWeight, max(Self.minWeight, newValue))
        weightText = Fmt.number(clamped)
    }

    /// Сохраняет запись. Возвращает true, если получилось.
    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard let weight = parsedWeight else { return false }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return DataStore.perform(context, action: "save weight", failure: "Вес не сохранён.") {
            if let entry = editingEntry {
                entry.weight = weight
                entry.date = date
                entry.note = cleanNote
            } else {
                context.insert(WeightEntry(date: date, weight: weight, note: cleanNote))
            }
        }
    }

    @discardableResult
    func delete(in context: ModelContext) -> Bool {
        guard let entry = editingEntry else { return false }
        return DataStore.perform(context, action: "delete weight", failure: "Запись веса не удалена.") {
            context.delete(entry)
        }
    }
}
