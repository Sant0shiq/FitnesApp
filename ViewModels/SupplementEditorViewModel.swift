import Foundation
import Observation
import SwiftData

/// Настройки одной добавки: название, стандартная доза, единица, включена, заметка.
/// Изменения влияют только на БУДУЩИЕ приёмы — история хранит свои копии.
@Observable
final class SupplementEditorViewModel {
    var name: String
    var dose: String
    var unit: String
    var timeOfDay: String
    var note: String
    var isActive: Bool
    var isDaily: Bool

    let supplement: Supplement

    init(supplement: Supplement) {
        self.supplement = supplement
        name = supplement.name
        dose = supplement.dose
        unit = supplement.unit
        timeOfDay = supplement.timeOfDay
        note = supplement.note
        isActive = supplement.isActive
        isDaily = supplement.isDaily
    }

    private func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canSave: Bool { !clean(name).isEmpty && !clean(dose).isEmpty }

    /// Единицы для выбора: стандартный список + текущая, если её там нет.
    var unitOptions: [String] {
        SupplementService.units.contains(unit) || unit.isEmpty
            ? SupplementService.units
            : [unit] + SupplementService.units
    }

    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard canSave else { return false }
        return DataStore.perform(context, action: "edit supplement", failure: "Настройки добавки не сохранены.") {
            supplement.name = clean(name)
            supplement.dose = clean(dose)
            supplement.unit = unit
            supplement.timeOfDay = clean(timeOfDay)
            supplement.note = clean(note)
            supplement.isActive = isActive
            supplement.isDaily = isDaily
        }
    }
}
