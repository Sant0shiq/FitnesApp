import XCTest
import SwiftData
@testable import FitnessApp

/// Общее сохранение (DataStore): ошибка действия откатывает его целиком, поэтому повторное
/// «Сохранить» после ошибки не создаёт дубль, а прежние правки не теряются.
@MainActor
final class DataStoreTests: XCTestCase {
    private struct InjectedFailure: Error {}

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    func testSuccessfulActionIsSaved() throws {
        let context = try makeContext()
        let saved = DataStore.perform(context, action: "test add", failure: "test") {
            context.insert(WaterEntry(date: .now, milliliters: 250))
        }
        XCTAssertTrue(saved)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [250])
    }

    func testFailedActionIsRolledBackSoRetryDoesNotDuplicate() throws {
        let context = try makeContext()
        let failed = DataStore.perform(context, action: "test failing add", failure: "test") {
            context.insert(WaterEntry(date: .now, milliliters: 250))
            throw InjectedFailure()
        }
        XCTAssertFalse(failed)
        XCTAssertFalse(context.hasChanges, "вставка откатилась")
        XCTAssertTrue(try context.fetch(FetchDescriptor<WaterEntry>()).isEmpty)

        // Повтор после ошибки — ровно одна запись.
        XCTAssertTrue(WaterService.add(250, to: .now, in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).count, 1)
    }

    func testEarlierEditsAreSavedBeforeActionAndKeptAfterItsFailure() throws {
        let context = try makeContext()
        let weight = WeightEntry(date: .now, weight: 100)
        context.insert(weight)
        try context.save()

        weight.weight = 99.5   // правка ещё не сохранена
        let failed = DataStore.perform(context, action: "test failing action", failure: "test") {
            context.insert(WaterEntry(date: .now, milliliters: 500))
            throw InjectedFailure()
        }
        XCTAssertFalse(failed)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).map(\.weight), [99.5],
                       "правка, сделанная до действия, сохранена до него и не откатилась")
        XCTAssertTrue(try context.fetch(FetchDescriptor<WaterEntry>()).isEmpty)
    }

    func testFormDeleteReportsSuccess() throws {
        let context = try makeContext()
        let entry = WeightEntry(date: .now, weight: 101)
        context.insert(entry)
        try context.save()
        let model = WeightEditorViewModel(entry: entry, lastWeight: nil)
        XCTAssertTrue(model.delete(in: context))
        XCTAssertTrue(try context.fetch(FetchDescriptor<WeightEntry>()).isEmpty)
    }
}
