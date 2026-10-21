import Foundation
import SwiftData

/// Замер окружности талии (обычно раз в неделю).
/// Основное правило этапа 5: одна запись на один день. Повторный замер за тот же день
/// заменяет значение (см. WaistEditorViewModel), а не создаёт дубль.
///
/// Идентификатор записи — встроенный в SwiftData (`entry.id`, он же `persistentModelID`).
@Model
final class WaistEntry {
    var date: Date = Date.now
    /// Окружность талии в сантиметрах.
    var centimeters: Double = 0
    var note: String = ""
    /// Когда запись создана на самом деле (этап 5).
    var createdAt: Date = Date.now

    init(date: Date = .now, centimeters: Double, note: String = "") {
        self.date = date
        self.centimeters = centimeters
        self.note = note
        self.createdAt = .now
    }
}
