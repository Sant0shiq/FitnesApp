import XCTest
@testable import FitnessApp

/// Ежедневные напоминания: расписание воды и триггеры.
final class DailyRemindersTests: XCTestCase {
    func testWaterHoursDefault() {
        XCTAssertEqual(DailyReminders.waterHours(start: 9, end: 21, every: 2), [9, 11, 13, 15, 17, 19, 21])
    }

    func testWaterHoursEdgeCases() {
        XCTAssertEqual(DailyReminders.waterHours(start: 10, end: 10, every: 3), [10])
        XCTAssertEqual(DailyReminders.waterHours(start: 8, end: 12, every: 3), [8, 11])
        XCTAssertTrue(DailyReminders.waterHours(start: 20, end: 9, every: 1).isEmpty)
        XCTAssertTrue(DailyReminders.waterHours(start: 9, end: 21, every: 0).isEmpty)
        XCTAssertTrue(DailyReminders.waterHours(start: -1, end: 25, every: 1).isEmpty)
    }

    func testDailyTriggerRepeatsAtTime() {
        let trigger = DailyReminders.dailyTrigger(hour: 21, minute: 30)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 21)
        XCTAssertEqual(trigger.dateComponents.minute, 30)
        XCTAssertNil(trigger.dateComponents.weekday, "каждый день, а не раз в неделю")
    }

    func testIdentifiersDoNotClashWithWeightReminder() {
        XCTAssertFalse(WeightReminder.identifier.hasPrefix(DailyReminders.waterPrefix))
        XCTAssertNotEqual(WeightReminder.identifier, DailyReminders.diaryIdentifier)
    }
}
