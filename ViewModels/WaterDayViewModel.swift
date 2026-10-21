import Foundation

/// Цифры для экрана «Вода» за один день.
struct WaterDayViewModel {
    /// Записи дня, новые сверху.
    let entries: [WaterEntry]
    let totalMl: Int
    let goalMl: Int

    init(entries: [WaterEntry], goalMl: Int) {
        self.entries = entries.sorted { $0.date > $1.date }
        self.totalMl = WaterService.total(entries)
        self.goalMl = goalMl
    }

    var remainingMl: Int { max(goalMl - totalMl, 0) }
    var isGoalReached: Bool { goalMl > 0 && totalMl >= goalMl }
    var progress: Double { goalMl > 0 ? Double(totalMl) / Double(goalMl) : 0 }
    var isEmpty: Bool { entries.isEmpty }
}

/// Итог одного дня для истории воды.
struct WaterDaySummary: Identifiable {
    let day: Date
    let totalMl: Int
    let count: Int
    var id: Date { day }

    /// Группирует все записи по дням, новые дни сверху.
    static func days(from entries: [WaterEntry]) -> [WaterDaySummary] {
        Dictionary(grouping: entries) { DayRange.start(of: $0.date) }
            .map { day, items in
                WaterDaySummary(day: day, totalMl: WaterService.total(items), count: items.count)
            }
            .sorted { $0.day > $1.day }
    }
}
