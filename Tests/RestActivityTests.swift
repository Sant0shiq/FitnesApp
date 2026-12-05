import XCTest
@testable import FitnessApp

/// Таймер отдыха на экране блокировки: состояние кодируется, таймер в приложении работает как раньше.
@MainActor
final class RestActivityTests: XCTestCase {
    func testContentStateRoundTrip() throws {
        let state = RestActivityAttributes.ContentState(endDate: Date(timeIntervalSince1970: 1_800_000_090), total: 90)
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(RestActivityAttributes.ContentState.self, from: data), state)
    }

    func testTimerStillWorksWithoutLiveActivities() {
        let timer = RestTimerModel()
        timer.start(seconds: 90)
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remaining, 90)
        timer.add(seconds: 30)
        XCTAssertEqual(timer.total, 120)
        timer.stop()
        XCTAssertFalse(timer.isRunning)
    }
}
