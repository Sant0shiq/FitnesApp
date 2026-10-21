import Foundation
import SwiftData

/// Одно взвешивание.
@Model
final class WeightEntry {
    var date: Date = Date.now
    /// Вес в килограммах.
    var weight: Double = 0
    var note: String = ""
    /// Откуда запись: "manual" — вручную, "health" — из Apple Health (на будущих этапах).
    var source: String = "manual"

    init(date: Date = .now, weight: Double, note: String = "", source: String = "manual") {
        self.date = date
        self.weight = weight
        self.note = note
        self.source = source
    }
}
