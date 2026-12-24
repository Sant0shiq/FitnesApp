import XCTest
import SwiftData
@testable import FitnessApp

@MainActor
final class YogaFlowsTests: XCTestCase {
    func testFlowsHaveSensibleLength() {
        XCTAssertEqual(YogaFlows.all.count, 3)
        for flow in YogaFlows.all {
            XCTAssertTrue((6...20).contains(flow.minutes), "\(flow.title): \(flow.minutes) мин")
            XCTAssertFalse(flow.poses.isEmpty)
            XCTAssertEqual(YogaFlows.steps(flow).reduce(0) { $0 + $1.seconds }, flow.totalSeconds)
        }
    }

    func testBothSidesExpandToTwoSteps() throws {
        let flow = try XCTUnwrap(YogaFlows.all.first { $0.id == "morning" })
        let steps = YogaFlows.steps(flow)
        XCTAssertEqual(steps.count, flow.poses.count + flow.poses.filter(\.bothSides).count)
        XCTAssertTrue(steps.contains { $0.title == "Воин II — левая" })
    }

    func testMinutesGoToDailyActivity() throws {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        let day = Date(timeIntervalSince1970: 1_798_000_000)
        try YogaFlows.logMinutes(15, day: day, in: context)
        try YogaFlows.logMinutes(10, day: day.addingTimeInterval(600), in: context)
        let records = try context.fetch(FetchDescriptor<DailyActivity>())
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.cardioMinutes, 25)
        XCTAssertEqual(records.first?.steps, 0)
    }
}
