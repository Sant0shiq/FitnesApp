import Foundation
import SwiftData

/// Сон и самочувствие: запись, замена за тот же день, недельные средние.
/// Только самонаблюдение: никаких диагнозов и категоричных выводов по одной ночи.
enum RecoveryLog {
    static let hoursRange = 0.0...16.0
    static let scale = 1...5

    /// Часы сна по времени отхода и подъёма (через полночь — тоже).
    static func hours(bedtime: Date, wake: Date) -> Double {
        var interval = wake.timeIntervalSince(bedtime)
        if interval < 0 { interval += 24 * 3600 }
        let hours = (interval / 3600 * 4).rounded() / 4
        return min(max(hours, hoursRange.lowerBound), hoursRange.upperBound)
    }

    /// Сон за день пробуждения: одна запись на день, повторная запись заменяет прежнюю.
    @discardableResult
    static func saveSleep(day: Date, hours: Double, quality: Int, awakenings: Int, note: String = "",
                          in context: ModelContext) throws -> SleepEntry {
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: start)
        let clampedHours = min(max(hours, hoursRange.lowerBound), hoursRange.upperBound)
        let clampedQuality = quality == 0 ? 0 : min(max(quality, scale.lowerBound), scale.upperBound)
        return try DataStore.commit(context, action: "save sleep") {
            let existing = try context.fetch(FetchDescriptor<SleepEntry>(
                predicate: #Predicate { $0.day >= start && $0.day < end }))
            let entry = existing.first ?? {
                let created = SleepEntry(day: start, hours: clampedHours)
                context.insert(created)
                return created
            }()
            // Дубликаты за тот же день (если вдруг появились) не удаляются молча — остаются в истории.
            entry.day = start
            entry.hours = clampedHours
            entry.quality = clampedQuality
            entry.awakenings = max(0, awakenings)
            entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            return entry
        }
    }

    /// Пометка записи сна, пришедшей из Apple Health.
    static let healthNote = "Из Здоровья"
    /// Меньше часа — скорее дневной сон или неполные данные, не записываем.
    static let minHealthMinutes = 60

    /// Записывает сон из Здоровья за день пробуждения. Свою запись пользователя не трогает;
    /// прежнюю запись из Здоровья обновляет. Возвращает true, если что-то записано.
    @discardableResult
    static func importHealthSleep(minutes: Int, day: Date, in context: ModelContext) throws -> Bool {
        guard minutes >= minHealthMinutes else { return false }
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: start)
        let hours = min((Double(minutes) / 60 * 4).rounded() / 4, hoursRange.upperBound)
        let existing = try context.fetch(FetchDescriptor<SleepEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end }))
        if let entry = existing.first {
            guard entry.note == healthNote, entry.hours != hours else { return false }
            try DataStore.commit(context, action: "update health sleep") { entry.hours = hours }
            return true
        }
        try DataStore.commit(context, action: "import health sleep") {
            context.insert(SleepEntry(day: start, hours: hours, note: healthNote))
        }
        return true
    }

    static func isFromHealth(_ entry: SleepEntry) -> Bool { entry.note == healthNote }

    @discardableResult
    static func saveCheckIn(mood: Int, stress: Int, energy: Int, motivation: Int = 0, note: String = "",
                            date: Date = .now, in context: ModelContext) throws -> MoodCheckIn {
        func clamp(_ v: Int) -> Int { v == 0 ? 0 : min(max(v, scale.lowerBound), scale.upperBound) }
        return try DataStore.commit(context, action: "save check-in") {
            let item = MoodCheckIn(date: date, mood: clamp(mood), stress: clamp(stress), energy: clamp(energy),
                                   motivation: clamp(motivation),
                                   note: note.trimmingCharacters(in: .whitespacesAndNewlines))
            context.insert(item)
            return item
        }
    }

    /// Среднее за последние `days` дней (включая сегодня); nil — данных нет.
    static func averageSleep(_ entries: [SleepEntry], days: Int = 7, now: Date = .now) -> Double? {
        let start = DayRange.shift(DayRange.start(of: now), byDays: -(days - 1))
        let values = entries.filter { $0.day >= start && $0.hours > 0 }.map(\.hours)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    static func average(_ checkIns: [MoodCheckIn], _ value: KeyPath<MoodCheckIn, Int>, days: Int = 7, now: Date = .now) -> Double? {
        let start = DayRange.shift(DayRange.start(of: now), byDays: -(days - 1))
        let values = checkIns.filter { $0.date >= start }.map { $0[keyPath: value] }.filter { $0 > 0 }
        guard !values.isEmpty else { return nil }
        return Double(values.reduce(0, +)) / Double(values.count)
    }

    /// Мягкая подсказка по неделе сна. Без диагнозов; одна плохая ночь — не повод для выводов.
    static func sleepNote(_ entries: [SleepEntry], now: Date = .now) -> String? {
        let start = DayRange.shift(DayRange.start(of: now), byDays: -6)
        let week = entries.filter { $0.day >= start && $0.hours > 0 }
        guard week.count >= 4, let average = averageSleep(entries, now: now) else { return nil }
        if average < 6.5 {
            return "За неделю в среднем \(Fmt.compact(average)) ч сна. Если тренировки идут тяжелее обычного, можно немного снизить нагрузку и лечь пораньше."
        }
        if average >= 7 {
            return "За неделю в среднем \(Fmt.compact(average)) ч сна — хорошая база для восстановления."
        }
        return nil
    }
}
