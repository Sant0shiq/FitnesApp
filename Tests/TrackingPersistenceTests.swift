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
    func testTrackingDataSurvivesReopeningPersistentStore() throws {
        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fitness-persistence-\\(UUID().uuidString).sqlite")
        defer {
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: storeURL.path + suffix)
            }
        }
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        do {
            let config = ModelConfiguration(url: storeURL)
            let container = try ModelContainer(
                for: WeightEntry.self, WaterEntry.self, WaistEntry.self,
                configurations: config
            )
            let context = ModelContext(container)
            context.insert(WeightEntry(date: day, weight: 109.8))
            context.insert(WaterEntry(date: day, milliliters: 350))
            context.insert(WaistEntry(date: day, centimeters: 101.5))
            try context.save()
        }
        do {
            let config = ModelConfiguration(url: storeURL)
            let reopened = try ModelContainer(
                for: WeightEntry.self, WaterEntry.self, WaistEntry.self,
                configurations: config
            )
            let context = ModelContext(reopened)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).first?.weight, 109.8)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).first?.milliliters, 350)
            XCTAssertEqual(try context.fetch(FetchDescriptor<WaistEntry>()).first?.centimeters, 101.5)
        }
    }

}
