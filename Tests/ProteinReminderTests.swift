import XCTest
@testable import FitnessApp

final class ProteinReminderTests: XCTestCase {
    private let cal = Calendar.current
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        cal.date(bySettingHour: hour, minute: minute, second: 0, of: cal.date(from: DateComponents(year: 2026, month: 12, day: 24))!)!
    }

    func testShortTodayGetsSpecificReminder() throws {
        let plan = ProteinReminder.plan(eatenProtein: 120, goal: 180, now: at(15), hour: 20, calendar: cal)
        XCTAssertEqual(plan.count, ProteinReminder.daysAhead)
        let today = try XCTUnwrap(plan.first)
        XCTAssertEqual(today.identifier, "protein-reminder-0")
        XCTAssertEqual(today.date, at(20))
        XCTAssertTrue(today.body.contains("60 г"), today.body)
    }

    func testGoalReachedSkipsToday() {
        let plan = ProteinReminder.plan(eatenProtein: 170, goal: 180, now: at(15), hour: 20, calendar: cal)
        XCTAssertFalse(plan.contains { $0.identifier == "protein-reminder-0" })
        XCTAssertEqual(plan.count, ProteinReminder.daysAhead - 1)
    }

    func testAfterHourSkipsToday() {
        let plan = ProteinReminder.plan(eatenProtein: 0, goal: 180, now: at(21), hour: 20, calendar: cal)
        XCTAssertFalse(plan.contains { $0.identifier == "protein-reminder-0" })
        XCTAssertTrue(plan.allSatisfy { $0.date > self.at(21) })
    }

    func testNoGoalNoPlan() {
        XCTAssertTrue(ProteinReminder.plan(eatenProtein: 0, goal: 0, now: at(10), hour: 20, calendar: cal).isEmpty)
    }

    func testIdeas() {
        XCTAssertTrue(ProteinReminder.idea(for: 25).contains("творог"))
        XCTAssertTrue(ProteinReminder.idea(for: 50).contains("грудка"))
        XCTAssertTrue(ProteinReminder.idea(for: 120).contains("протеин"))
    }
}
