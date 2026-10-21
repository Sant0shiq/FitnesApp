import Foundation
import SwiftData

/// Добавление и удаление воды, цель на день.
enum WaterService {
    /// Быстрые кнопки.
    static let quickAmounts = [250, 500, 750]
    /// Допустимый объём одной записи, мл.
    static let amountRange = 1...5000
    /// Допустимая цель на день, мл.
    static let goalRange = 500...8000
    static let goalStep = 250

    /// Сумма за день в миллилитрах.
    static func total(_ entries: [WaterEntry]) -> Int {
        entries.reduce(0) { $0 + $1.milliliters }
    }

    /// Добавляет воду в выбранный день. Возвращает false, если объём вне допустимого диапазона.
    /// Для сегодняшнего дня время — текущее, для прошлого — тот день с текущим временем суток.
    @discardableResult
    static func add(_ milliliters: Int, to day: Date, in context: ModelContext) -> Bool {
        guard amountRange.contains(milliliters) else { return false }
        let entry = WaterEntry(date: DayRange.entryDate(for: day), milliliters: milliliters)
        context.insert(entry)
        try? context.save()
        return true
    }

    /// Удаляет одну ошибочную запись.
    static func delete(_ entry: WaterEntry, in context: ModelContext) {
        context.delete(entry)
        try? context.save()
    }

    /// Сохраняет новую цель на день.
    static func setGoal(_ milliliters: Int, in context: ModelContext) {
        let settings = SettingsService.ensureSettings(in: context)
        settings.waterGoalMl = min(max(milliliters, goalRange.lowerBound), goalRange.upperBound)
        try? context.save()
    }
}
