import Foundation
import Observation
import SwiftData

/// Приём с указанием дозы и времени: новый (ещё один приём) или правка записи из истории.
@Observable
final class IntakeEditorViewModel {
    var dose: String
    var unit: String
    var date: Date

    /// Для нового приёма — добавка. Для правки — nil.
    let supplement: Supplement?
    /// Для правки — запись. Для нового приёма — nil.
    let intake: SupplementIntake?
    let title: String

    /// Новый приём: подставляется стандартная доза и текущее время (или выбранный день).
    init(supplement: Supplement, date: Date = .now) {
        self.supplement = supplement
        intake = nil
        title = supplement.name
        dose = supplement.dose
        unit = supplement.unit
        self.date = date
    }

    /// Правка записи из истории.
    init(intake: SupplementIntake) {
        supplement = nil
        self.intake = intake
        title = intake.supplementName
        dose = intake.doseTaken
        unit = intake.unit
        date = intake.date
    }

    var isEditing: Bool { intake != nil }

    var canSave: Bool {
        !dose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var unitOptions: [String] {
        SupplementService.units.contains(unit) || unit.isEmpty
            ? SupplementService.units
            : [unit] + SupplementService.units
    }

    @discardableResult
    func save(in context: ModelContext) -> Bool {
        guard canSave else { return false }
        let cleanDose = dose.trimmingCharacters(in: .whitespacesAndNewlines)
        if let intake {
            return DataStore.perform(context, action: "edit intake", failure: "Приём не сохранён.") {
                intake.doseTaken = cleanDose
                intake.unit = unit
                intake.date = date
            }
        } else if let supplement {
            return SupplementService.addIntake(of: supplement, dose: cleanDose, unit: unit, date: date, in: context)
        }
        return true
    }

    @discardableResult
    func delete(in context: ModelContext) -> Bool {
        guard let intake else { return false }
        return SupplementService.delete(intake, in: context)
    }
}
