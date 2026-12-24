import Foundation
import HealthKit
import OSLog
import SwiftData

/// Итоги дня из Apple Health.
struct HealthDayTotals: Equatable {
    /// Начало дня (00:00).
    let day: Date
    let steps: Int
    let activeKcal: Double
}

/// Сон и пульс покоя — только для показа, в базу не пишутся.
struct HealthVitals: Equatable {
    var sleepMinutes: Int?
    var restingHeartRate: Double?
}

/// Откуда читаются данные Здоровья. В тестах подменяется заглушкой.
protocol HealthDataSource {
    var isAvailable: Bool { get }
    func requestAuthorization() async throws
    func dailyTotals(from start: Date, to end: Date) async throws -> [HealthDayTotals]
    func vitals(now: Date) async throws -> HealthVitals
}

enum HealthSyncError: LocalizedError {
    case unavailable
    case failed

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Apple Health недоступен на этом устройстве."
        case .failed:
            return "Не удалось прочитать данные Здоровья. Если приложение установлено с бесплатным Apple ID, доступ к Здоровью может быть закрыт подписью."
        }
    }
}

/// Синхронизация с Apple Health: только чтение.
///
/// Шаги и активные калории за последние дни записываются в `DailyActivity` (одна запись на день,
/// данные из Здоровья заменяют прежние значения шагов и калорий, кардио-минуты не трогаются).
/// Ничего не удаляется и в Здоровье ничего не пишется. Apple Watch пишет в Здоровье сам,
/// поэтому шаги и калории с часов приходят тем же путём.
enum HealthSync {
    static let enabledKey = "healthSyncEnabled"
    static let lastSyncKey = "healthLastSync"
    /// Сколько последних дней перечитывать (включая сегодня).
    static let daysBack = 7
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "health")

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    /// Читает последние дни и обновляет `DailyActivity`. Возвращает, сколько дней обновлено.
    @MainActor
    @discardableResult
    static func sync(source: HealthDataSource, in context: ModelContext, now: Date = .now) async throws -> Int {
        guard source.isAvailable else { throw HealthSyncError.unavailable }
        let calendar = Calendar.current
        let end = now
        let start = calendar.date(byAdding: .day, value: -(daysBack - 1), to: calendar.startOfDay(for: now)) ?? calendar.startOfDay(for: now)
        let totals: [HealthDayTotals]
        do {
            totals = try await source.dailyTotals(from: start, to: end)
        } catch {
            logger.error("Health read failed: \(error.localizedDescription, privacy: .public)")
            throw HealthSyncError.failed
        }
        let changed = try apply(totals, in: context)
        // Сон с часов или iPhone: только если за сегодня нет своей записи (ручной ввод важнее).
        if let minutes = try? await source.vitals(now: now).sleepMinutes {
            try? RecoveryLog.importHealthSleep(minutes: minutes, day: now, in: context)
        }
        UserDefaults.standard.set(now.timeIntervalSinceReferenceDate, forKey: lastSyncKey)
        return changed
    }

    /// Записывает итоги дней в `DailyActivity` одной транзакцией. Пустые дни (0 шагов и 0 ккал)
    /// не создают новых записей. Возвращает число изменённых или созданных записей.
    @discardableResult
    static func apply(_ totals: [HealthDayTotals], in context: ModelContext) throws -> Int {
        try DataStore.commit(context, action: "health sync") {
            var changed = 0
            let calendar = Calendar.current
            for item in totals {
                let dayStart = calendar.startOfDay(for: item.day)
                guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { continue }
                let descriptor = FetchDescriptor<DailyActivity>(
                    predicate: #Predicate<DailyActivity> { $0.day >= dayStart && $0.day < dayEnd },
                    sortBy: [SortDescriptor(\.day)]
                )
                let existing = try context.fetch(descriptor)
                if let record = existing.first {
                    let kcal = (item.activeKcal * 10).rounded() / 10
                    if record.steps != item.steps || record.activeKcal != kcal {
                        record.steps = item.steps
                        record.activeKcal = kcal
                        changed += 1
                    }
                } else if item.steps > 0 || item.activeKcal > 0 {
                    context.insert(DailyActivity(day: dayStart, steps: item.steps, activeKcal: (item.activeKcal * 10).rounded() / 10))
                    changed += 1
                }
            }
            return changed
        }
    }
}

/// Настоящий источник — HealthKit.
final class HealthKitSource: HealthDataSource {
    private let store = HKHealthStore()

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        let quantities: [HKQuantityTypeIdentifier] = [.stepCount, .activeEnergyBurned, .restingHeartRate]
        for identifier in quantities {
            if let type = HKObjectType.quantityType(forIdentifier: identifier) { types.insert(type) }
        }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(sleep) }
        return types
    }

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async throws {
        guard isAvailable else { throw HealthSyncError.unavailable }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
        } catch {
            HealthSync.logger.error("Health authorization failed: \(error.localizedDescription, privacy: .public)")
            throw HealthSyncError.failed
        }
    }

    func dailyTotals(from start: Date, to end: Date) async throws -> [HealthDayTotals] {
        async let steps = dailySums(.stepCount, unit: .count(), from: start, to: end)
        async let energy = dailySums(.activeEnergyBurned, unit: .kilocalorie(), from: start, to: end)
        let stepsByDay = try await steps
        let energyByDay = try await energy
        let days = Set(stepsByDay.keys).union(energyByDay.keys).sorted()
        return days.map { day in
            HealthDayTotals(
                day: day,
                steps: Int((stepsByDay[day] ?? 0).rounded()),
                activeKcal: energyByDay[day] ?? 0
            )
        }
    }

    func vitals(now: Date) async throws -> HealthVitals {
        async let sleep = sleepMinutes(endingAround: now)
        async let pulse = latestRestingHeartRate(before: now)
        return HealthVitals(sleepMinutes: try await sleep, restingHeartRate: try await pulse)
    }

    // MARK: - Запросы

    /// Суммы по дням. Здоровье само убирает двойной счёт iPhone + Apple Watch.
    private func dailySums(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async throws -> [Date: Double] {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return [:] }
        let calendar = Calendar.current
        let anchor = calendar.startOfDay(for: start)
        let predicate = HKQuery.predicateForSamples(withStart: anchor, end: end)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: anchor,
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                var result: [Date: Double] = [:]
                collection?.enumerateStatistics(from: anchor, to: end) { statistics, _ in
                    if let sum = statistics.sumQuantity() {
                        result[calendar.startOfDay(for: statistics.startDate)] = sum.doubleValue(for: unit)
                    }
                }
                continuation.resume(returning: result)
            }
            store.execute(query)
        }
    }

    /// Сон за прошедшую ночь: с 18:00 вчера до текущего момента, только фазы сна (без «в кровати»).
    private func sleepMinutes(endingAround now: Date) async throws -> Int? {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .hour, value: -6, to: startOfToday) ?? startOfToday
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
        let samples: [HKCategorySample] = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: (samples as? [HKCategorySample]) ?? [])
                }
            }
            store.execute(query)
        }
        let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
        let intervals = samples
            .filter { asleep.contains($0.value) }
            .map { DateInterval(start: max($0.startDate, start), end: min($0.endDate, now)) }
        let minutes = HealthMath.mergedMinutes(intervals)
        return minutes > 0 ? minutes : nil
    }

    private func latestRestingHeartRate(before now: Date) async throws -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else { return nil }
        let start = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: [sort]) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let value = (samples?.first as? HKQuantitySample)?
                    .quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }
}

/// Расчёты без HealthKit, чтобы их можно было проверить тестами.
enum HealthMath {
    /// Суммарная длительность интервалов в минутах без двойного счёта перекрытий
    /// (iPhone и Apple Watch могут записать один и тот же сон).
    static func mergedMinutes(_ intervals: [DateInterval]) -> Int {
        let sorted = intervals.filter { $0.duration > 0 }.sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in sorted {
            if let open = current, interval.start <= open.end {
                current = DateInterval(start: open.start, end: max(open.end, interval.end))
            } else {
                if let open = current { total += open.duration }
                current = interval
            }
        }
        if let open = current { total += open.duration }
        return Int((total / 60).rounded())
    }
}
