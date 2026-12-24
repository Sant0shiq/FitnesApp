import XCTest
@testable import FitnessApp

final class PenaltyAlarmTests: XCTestCase {
    func testAlarmIDIsStable() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "alarm-\(UUID().uuidString)"))
        let first = PenaltyAlarm.alarmID(defaults)
        XCTAssertEqual(PenaltyAlarm.alarmID(defaults), first)
    }

    func testDisabledByDefault() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "alarm-\(UUID().uuidString)"))
        XCTAssertFalse(PenaltyAlarm.isEnabled(defaults))
        defaults.set(true, forKey: PenaltyAlarm.enabledKey)
        XCTAssertEqual(PenaltyAlarm.isEnabled(defaults), PenaltyAlarm.isSupported)
    }

    func testWakeIsAtSeven() throws {
        let cal = Calendar.current
        let now = cal.date(bySettingHour: 22, minute: 0, second: 0, of: .now)!
        let wake = try XCTUnwrap(HunterUrgent.nextWakeDate(after: now))
        XCTAssertEqual(cal.component(.hour, from: wake), 7)
        XCTAssertGreaterThan(wake, now)
    }
}
