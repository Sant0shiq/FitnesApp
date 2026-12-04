import XCTest
import SwiftData
@testable import FitnessApp

/// Синхронизация с Apple Health без настоящего HealthKit: заглушка источника.
@MainActor
final class HealthSyncTests: XCTestCase {
    private final class StubSource: HealthDataSource {
        var isAvailable = true
        var totals: [HealthDayTotals] = []
        var shouldFail = false
        private(set) var requestedRange: (Date, Date)?

        func requestAuthorization() async throws {}

        func dailyTotals(from start: Date, to end: Date) async throws -> [HealthDayTotals] {
            requestedRange = (start, end)
            if shouldFail { throw URLError(.unknown) }
            return totals
        }

        func vitals(now: Date) async throws -> HealthVitals { HealthVitals() }
    }

    private let calendar = Calendar.current
    private lazy var now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 15))!
    private lazy var today = calendar.startOfDay(for: now)
    private lazy var yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func activities(_ context: ModelContext) throws -> [DailyActivity] {
        try context.fetch(FetchDescriptor<DailyActivity>(sortBy: [SortDescriptor(\.day)]))
    }

    func testApplyCreatesOneRecordPerDayAndSkipsEmptyDays() throws {
        let context = try makeContext()
        let changed = try HealthSync.apply([
            HealthDayTotals(day: yesterday, steps: 8000, activeKcal: 420.26),
            HealthDayTotals(day: today.addingTimeInterval(3600), steps: 1200, activeKcal: 80),
            HealthDayTotals(day: calendar.date(byAdding: .day, value: -2, to: today)!, steps: 0, activeKcal: 0)
        ], in: context)

        XCTAssertEqual(changed, 2)
        let records = try activities(context)
        XCTAssertEqual(records.map(\.day), [yesterday, today])
        XCTAssertEqual(records.map(\.steps), [8000, 1200])
        XCTAssertEqual(records.first?.activeKcal, 420.3)
        XCTAssertFalse(context.hasChanges)
    }

    func testApplyUpdatesExistingDayAndKeepsCardio() throws {
        let context = try makeContext()
        context.insert(DailyActivity(day: today, steps: 100, activeKcal: 5, cardioMinutes: 25))
        try context.save()

        try HealthSync.apply([HealthDayTotals(day: today, steps: 6400, activeKcal: 300)], in: context)
        let unchanged = try HealthSync.apply([HealthDayTotals(day: today, steps: 6400, activeKcal: 300)], in: context)

        let records = try activities(context)
        XCTAssertEqual(records.count, 1, "Повторная синхронизация не создаёт дублей")
        XCTAssertEqual(records.first?.steps, 6400)
        XCTAssertEqual(records.first?.activeKcal, 300)
        XCTAssertEqual(records.first?.cardioMinutes, 25, "Кардио-минуты не трогаются")
        XCTAssertEqual(unchanged, 0)
    }

    func testApplyNeverDeletesRecords() throws {
        let context = try makeContext()
        context.insert(DailyActivity(day: yesterday, steps: 5000))
        try context.save()

        try HealthSync.apply([HealthDayTotals(day: today, steps: 10, activeKcal: 1)], in: context)

        XCTAssertEqual(try activities(context).map(\.steps), [5000, 10])
    }

    func testSyncReadsLastSevenDays() async throws {
        let context = try makeContext()
        let source = StubSource()
        source.totals = [HealthDayTotals(day: today, steps: 3000, activeKcal: 150)]

        let changed = try await HealthSync.sync(source: source, in: context, now: now)

        XCTAssertEqual(changed, 1)
        XCTAssertEqual(source.requestedRange?.0, calendar.date(byAdding: .day, value: -6, to: today))
        XCTAssertEqual(source.requestedRange?.1, now)
        XCTAssertEqual(try activities(context).first?.steps, 3000)
    }

    func testSyncFailureLeavesDataUntouched() async throws {
        let context = try makeContext()
        context.insert(DailyActivity(day: today, steps: 4321))
        try context.save()
        let source = StubSource()
        source.shouldFail = true

        do {
            try await HealthSync.sync(source: source, in: context, now: now)
            XCTFail("Ожидалась ошибка")
        } catch let error as HealthSyncError {
            XCTAssertEqual(error, .failed)
        }
        XCTAssertEqual(try activities(context).first?.steps, 4321)

        source.isAvailable = false
        do {
            try await HealthSync.sync(source: source, in: context, now: now)
            XCTFail("Ожидалась ошибка")
        } catch let error as HealthSyncError {
            XCTAssertEqual(error, .unavailable)
        }
    }

    func testMergedSleepMinutesDoesNotDoubleCountOverlaps() {
        let base = today
        let intervals = [
            DateInterval(start: base, duration: 3 * 3600),                       // 00:00–03:00 (iPhone)
            DateInterval(start: base.addingTimeInterval(2 * 3600), duration: 2 * 3600), // 02:00–04:00 (часы)
            DateInterval(start: base.addingTimeInterval(5 * 3600), duration: 1800)      // 05:00–05:30
        ]
        XCTAssertEqual(HealthMath.mergedMinutes(intervals), 4 * 60 + 30)
        XCTAssertEqual(HealthMath.mergedMinutes([]), 0)
    }

    func testSleepText() {
        XCTAssertEqual(HealthSettingsView.sleepText(452), "7 ч 32 мин")
    }
}
