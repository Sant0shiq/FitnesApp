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

    /// Добавляет воду в выбранный день. Возвращает false, если объём вне допустимого диапазона
    /// или запись не сохранилась (тогда пользователь видит ошибку).
    /// Для сегодняшнего дня время — текущее, для прошлого — тот день с текущим временем суток.
    @discardableResult
    static func add(_ milliliters: Int, to day: Date, in context: ModelContext) -> Bool {
        guard amountRange.contains(milliliters) else { return false }
        return DataStore.perform(context, action: "add water", failure: "Вода не добавлена.") {
            context.insert(WaterEntry(date: DayRange.entryDate(for: day), milliliters: milliliters))
        }
    }

    /// Удаляет одну ошибочную запись.
    @discardableResult
    static func delete(_ entry: WaterEntry, in context: ModelContext) -> Bool {
        DataStore.perform(context, action: "delete water", failure: "Запись воды не удалена.") {
            context.delete(entry)
        }
    }

    /// Сохраняет новую цель на день.
    @discardableResult
    static func setGoal(_ milliliters: Int, in context: ModelContext) -> Bool {
        let settings = SettingsService.ensureSettings(in: context)
        return DataStore.perform(context, action: "set water goal", failure: "Цель по воде не сохранена.") {
            settings.waterGoalMl = min(max(milliliters, goalRange.lowerBound), goalRange.upperBound)
        }
    }
}
