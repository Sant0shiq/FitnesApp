import Foundation
import SwiftData

/// Активность за день: шаги, активные калории, кардио.
@Model
final class DailyActivity {
    /// Начало дня (00:00), к которому относится запись.
    var day: Date = Date.now
    var steps: Int = 0
    var activeKcal: Double = 0
    var cardioMinutes: Int = 0

    init(day: Date, steps: Int = 0, activeKcal: Double = 0, cardioMinutes: Int = 0) {
        self.day = Calendar.current.startOfDay(for: day)
        self.steps = steps
        self.activeKcal = activeKcal
        self.cardioMinutes = cardioMinutes
    }
}
