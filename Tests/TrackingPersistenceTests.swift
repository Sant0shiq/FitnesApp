import XCTest
import SwiftData
@testable import FitnessApp

@MainActor
final class TrackingPersistenceTests: XCTestCase {
    func testWeightWaterAndWaistCanBeSavedAndFetched() throws {
        let container = try ModelContainer(
            for: WeightEntry.self, WaterEntry.self, WaistEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        context.insert(WeightEntry(date: day, weight: 110.5, note: "Morning"))
        context.insert(WaterEntry(date: day, milliliters: 250))
        context.insert(WaterEntry(date: day, milliliters: 500))
        context.insert(WaistEntry(date: day, centimeters: 102.4))
        try context.save()

        let reader = ModelContext(container)
        let weights = try reader.fetch(FetchDescriptor<WeightEntry>())
        let water = try reader.fetch(FetchDescriptor<WaterEntry>())
        let waists = try reader.fetch(FetchDescriptor<WaistEntry>())
        XCTAssertEqual(weights.count, 1)
        XCTAssertEqual(weights.first?.weight, 110.5)
        XCTAssertEqual(weights.first?.note, "Morning")
        XCTAssertEqual(water.count, 2)
        XCTAssertEqual(water.reduce(0) { $0 + $1.milliliters }, 750)
        XCTAssertEqual(waists.count, 1)
        XCTAssertEqual(waists.first?.centimeters, 102.4)
    }

    func testDeletingWaterEntryKeepsOtherRecords() throws {
        let container = try ModelContainer(
            for: WeightEntry.self, WaterEntry.self, WaistEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let first = WaterEntry(milliliters: 250)
        context.insert(first)
        context.insert(WaterEntry(milliliters: 500))
        try context.save()
        context.delete(first)
        try context.save()
        let remaining = try ModelContext(container).fetch(FetchDescriptor<WaterEntry>())
        XCTAssertEqual(remaining.count, 1)
        XCTAssertEqual(remaining.first?.milliliters, 500)
    }
}
