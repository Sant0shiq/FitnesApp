import XCTest
import SwiftData
@testable import FitnessApp

@MainActor
final class RecoveryLogTests: XCTestCase {
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 9))!

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func day(_ offset: Int) -> Date { DayRange.shift(DayRange.start(of: now), byDays: offset) }

    func testHoursAcrossMidnight() {
        let bed = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 23, minute: 30))!
        let wake = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 7))!
        XCTAssertEqual(RecoveryLog.hours(bedtime: bed, wake: wake), 7.5)
        // Только время суток (подъём «раньше» отхода) — тоже через полночь.
        XCTAssertEqual(RecoveryLog.hours(bedtime: wake.addingTimeInterval(16 * 3600), wake: wake), 8)
    }

    func testSleepSameDayIsReplaced() throws {
        let context = try makeContext()
        try RecoveryLog.saveSleep(day: now, hours: 6, quality: 3, awakenings: 2, in: context)
        try RecoveryLog.saveSleep(day: now.addingTimeInterval(3600), hours: 7.5, quality: 9, awakenings: -1, in: context)
        let all = try context.fetch(FetchDescriptor<SleepEntry>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.hours, 7.5)
        XCTAssertEqual(all.first?.quality, 5, "шкала ограничена 1–5")
        XCTAssertEqual(all.first?.awakenings, 0)
        try RecoveryLog.saveSleep(day: day(-1), hours: 8, quality: 0, awakenings: 0, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SleepEntry>()).count, 2)
    }

    func testCheckInsAccumulateAndAverage() throws {
        let context = try makeContext()
        try RecoveryLog.saveCheckIn(mood: 4, stress: 2, energy: 3, date: now, in: context)
        try RecoveryLog.saveCheckIn(mood: 2, stress: 0, energy: 5, date: now, in: context)
        try RecoveryLog.saveCheckIn(mood: 1, stress: 5, energy: 1, date: day(-10), in: context)
        let items = try context.fetch(FetchDescriptor<MoodCheckIn>())
        XCTAssertEqual(items.count, 3)
        XCTAssertEqual(RecoveryLog.average(items, \.energy, now: now), 4)
        XCTAssertEqual(RecoveryLog.average(items, \.stress, now: now), 2, "0 — не указано, не учитывается")
    }

    func testSleepNoteNeedsSeveralNights() throws {
        let short = (0..<3).map { SleepEntry(day: day(-$0), hours: 5) }
        XCTAssertNil(RecoveryLog.sleepNote(short, now: now), "по 1–3 ночам выводов нет")
        let week = (0..<5).map { SleepEntry(day: day(-$0), hours: 5.5) }
        XCTAssertTrue(try XCTUnwrap(RecoveryLog.sleepNote(week, now: now)).contains("снизить нагрузку"))
        let good = (0..<5).map { SleepEntry(day: day(-$0), hours: 8) }
        XCTAssertTrue(try XCTUnwrap(RecoveryLog.sleepNote(good, now: now)).contains("хорошая база"))
        let old = (10..<16).map { SleepEntry(day: day(-$0), hours: 4) }
        XCTAssertNil(RecoveryLog.averageSleep(old, now: now))
    }

    func testHealthSleepDoesNotOverrideManualEntry() throws {
        let context = try makeContext()
        XCTAssertFalse(try RecoveryLog.importHealthSleep(minutes: 40, day: now, in: context), "меньше часа — не пишем")
        XCTAssertTrue(try RecoveryLog.importHealthSleep(minutes: 445, day: now, in: context))
        var all = try context.fetch(FetchDescriptor<SleepEntry>())
        XCTAssertEqual(all.first?.hours, 7.5)
        XCTAssertTrue(RecoveryLog.isFromHealth(try XCTUnwrap(all.first)))
        // Повторная синхронизация обновляет запись из Здоровья.
        XCTAssertTrue(try RecoveryLog.importHealthSleep(minutes: 480, day: now, in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<SleepEntry>()).first?.hours, 8)
        // Ручная правка важнее: Здоровье её больше не трогает.
        try RecoveryLog.saveSleep(day: now, hours: 6, quality: 3, awakenings: 1, in: context)
        XCTAssertFalse(try RecoveryLog.importHealthSleep(minutes: 500, day: now, in: context))
        all = try context.fetch(FetchDescriptor<SleepEntry>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.hours, 6)
        XCTAssertFalse(RecoveryLog.isFromHealth(try XCTUnwrap(all.first)))
    }
}
