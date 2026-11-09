import XCTest
import SwiftData
@testable import FitnessApp

/// Вес: одна запись за календарный день (по часовому поясу iPhone).
/// Повторный ввод за тот же день находит прежнюю запись, и с подтверждением её значение заменяется.
@MainActor
final class WeightSameDayTests: XCTestCase {
    private var calendar: Calendar { Calendar.current }

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// Местное время: часы и минуты, `day` дней от 1 марта 2026.
    private func local(_ hour: Int, _ minute: Int = 0, day: Int = 0) -> Date {
        var components = DateComponents(year: 2026, month: 3, day: 1 + day, hour: hour, minute: minute)
        components.timeZone = calendar.timeZone
        return calendar.date(from: components)!
    }

    private func newEntryModel(at date: Date, weight: String) -> WeightEditorViewModel {
        let model = WeightEditorViewModel(entry: nil, lastWeight: nil)
        model.date = date
        model.weightText = weight
        return model
    }

    private func weights(_ context: ModelContext) throws -> [Double] {
        try context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\WeightEntry.date)])).map(\.weight)
    }

    func testSecondEntrySameLocalDayIsFoundEvenAcrossHours() throws {
        let context = try makeContext()
        XCTAssertTrue(newEntryModel(at: local(7), weight: "110,2").save(in: context))

        let evening = newEntryModel(at: local(23, 59), weight: "109,8")
        let existing = try XCTUnwrap(evening.sameDayEntry(in: context))
        XCTAssertEqual(existing.weight, 110.2)
    }

    func testNextLocalDayIsNotTheSameDay() throws {
        let context = try makeContext()
        XCTAssertTrue(newEntryModel(at: local(23, 59), weight: "110").save(in: context))
        XCTAssertNil(try newEntryModel(at: local(0, 1, day: 1), weight: "109,9").sameDayEntry(in: context))
    }

    func testReplaceUpdatesExistingWithoutDuplicate() throws {
        let context = try makeContext()
        XCTAssertTrue(newEntryModel(at: local(7), weight: "110,2").save(in: context))

        let again = newEntryModel(at: local(9), weight: "109,6")
        let existing = try XCTUnwrap(again.sameDayEntry(in: context))
        XCTAssertTrue(again.save(in: context, replacing: existing))

        XCTAssertEqual(try weights(context), [109.6], "в дне одна запись с новым значением")
    }

    func testReplaceKeepsOldNoteWhenNewNoteIsEmpty() throws {
        let context = try makeContext()
        let first = newEntryModel(at: local(7), weight: "110")
        first.note = "После сна"
        XCTAssertTrue(first.save(in: context))

        let again = newEntryModel(at: local(8), weight: "109,9")
        XCTAssertTrue(again.save(in: context, replacing: try XCTUnwrap(again.sameDayEntry(in: context))))
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).first?.note, "После сна")
    }

    func testEditingEntryMovedOntoDayWithEntryLeavesOneEntry() throws {
        let context = try makeContext()
        XCTAssertTrue(newEntryModel(at: local(7), weight: "110").save(in: context))
        XCTAssertTrue(newEntryModel(at: local(7, day: 1), weight: "109,5").save(in: context))
        let moved = try XCTUnwrap(try context.fetch(FetchDescriptor<WeightEntry>()).first { $0.weight == 109.5 })

        // Запись второго дня переносят на первый день.
        let edit = WeightEditorViewModel(entry: moved, lastWeight: nil)
        edit.date = local(20)
        let existing = try XCTUnwrap(edit.sameDayEntry(in: context))
        XCTAssertEqual(existing.weight, 110)
        XCTAssertTrue(edit.save(in: context, replacing: existing))

        XCTAssertEqual(try weights(context), [109.5])
    }

    func testEditingOwnEntryIsNotAConflict() throws {
        let context = try makeContext()
        XCTAssertTrue(newEntryModel(at: local(7), weight: "110").save(in: context))
        let entry = try XCTUnwrap(try context.fetch(FetchDescriptor<WeightEntry>()).first)
        let edit = WeightEditorViewModel(entry: entry, lastWeight: nil)
        edit.weightText = "109,7"
        XCTAssertNil(try edit.sameDayEntry(in: context))
        XCTAssertTrue(edit.save(in: context))
        XCTAssertEqual(try weights(context), [109.7])
    }

    func testOldDuplicatesAreNotDeletedLatestIsOffered() throws {
        // Записи, сделанные до этого правила: две за день. Ничего не удаляется само.
        let context = try makeContext()
        context.insert(WeightEntry(date: local(7), weight: 110))
        context.insert(WeightEntry(date: local(21), weight: 110.8))
        try context.save()

        let again = newEntryModel(at: local(22), weight: "110,5")
        XCTAssertEqual(try XCTUnwrap(again.sameDayEntry(in: context)).weight, 110.8, "предлагается последняя за день")
        XCTAssertTrue(again.save(in: context, replacing: try XCTUnwrap(again.sameDayEntry(in: context))))
        XCTAssertEqual(try weights(context), [110, 110.5])
    }

    func testFetchErrorIsReportedNotTreatedAsNoEntry() throws {
        // Ошибка чтения не должна превращаться в «записи за день нет» — иначе появится дубль.
        struct FetchFailed: Error {}
        let context = try makeContext()
        XCTAssertTrue(newEntryModel(at: local(7), weight: "110").save(in: context))
        let again = newEntryModel(at: local(9), weight: "109,6")
        XCTAssertThrowsError(try again.sameDayEntry(in: context) { _ in throw FetchFailed() }) {
            XCTAssertTrue($0 is FetchFailed)
        }
        XCTAssertEqual(try weights(context), [110], "ничего не добавлено")
    }
}
