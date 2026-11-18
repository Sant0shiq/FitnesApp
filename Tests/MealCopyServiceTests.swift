import XCTest
import SwiftData
@testable import FitnessApp

/// «Повторить приём пищи»: поиск прошлого дня и копирование записей.
@MainActor
final class MealCopyServiceTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// `hour` часов дня `offset` относительно 15 марта 2026.
    private func day(_ offset: Int, hour: Int = 9) -> Date {
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: hour))!
        return Calendar.current.date(byAdding: .day, value: offset, to: base)!
    }

    private func add(_ context: ModelContext, _ name: String, _ type: MealType, at date: Date, kcal: Double) {
        context.insert(MealEntry(
            date: date,
            mealType: type,
            name: name,
            grams: 100,
            nutrition: NutritionValues(kcal: kcal, protein: 10, fat: 5, carbs: 20)
        ))
    }

    private func entries(on date: Date, _ context: ModelContext) throws -> [MealEntry] {
        let start = DayRange.start(of: date)
        let end = DayRange.nextDayStart(after: date)
        return try context.fetch(FetchDescriptor<MealEntry>(
            predicate: #Predicate<MealEntry> { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\MealEntry.name)]
        ))
    }

    func testSuggestionFindsLatestPreviousDayWithThatMeal() throws {
        let context = try makeContext()
        add(context, "Овсянка", .breakfast, at: day(-3), kcal: 300)
        add(context, "Яйца", .breakfast, at: day(-3, hour: 10), kcal: 150)
        add(context, "Плов", .lunch, at: day(-1, hour: 13), kcal: 540)
        add(context, "Сырники", .breakfast, at: day(0), kcal: 400)   // тот же день — не в счёт
        try context.save()

        let breakfast = try XCTUnwrap(MealCopyService.suggestion(for: .breakfast, before: day(0), in: context))
        XCTAssertEqual(breakfast, MealRepeatSuggestion(sourceDay: DayRange.start(of: day(-3)), itemsCount: 2, kcal: 450))

        let wholeDay = try XCTUnwrap(MealCopyService.suggestion(for: nil, before: day(0), in: context))
        XCTAssertEqual(wholeDay.sourceDay, DayRange.start(of: day(-1)))
        XCTAssertEqual(wholeDay.itemsCount, 1)

        XCTAssertNil(try MealCopyService.suggestion(for: .dinner, before: day(0), in: context))
    }

    func testSuggestionIgnoresDaysOlderThanLookback() throws {
        let context = try makeContext()
        add(context, "Старое", .lunch, at: day(-(MealCopyService.lookbackDays + 1)), kcal: 500)
        try context.save()
        XCTAssertNil(try MealCopyService.suggestion(for: .lunch, before: day(0), in: context))
    }

    func testCopyMealCreatesNewEntriesAndKeepsOriginals() throws {
        let context = try makeContext()
        add(context, "Овсянка", .breakfast, at: day(-1), kcal: 300)
        add(context, "Яйца", .breakfast, at: day(-1), kcal: 150)
        add(context, "Плов", .lunch, at: day(-1, hour: 13), kcal: 540)
        try context.save()

        let copied = try MealCopyService.copy(.breakfast, from: day(-1), to: day(0), in: context, now: day(0, hour: 8))

        XCTAssertEqual(copied, 2)
        let today = try entries(on: day(0), context)
        XCTAssertEqual(today.map(\.name), ["Овсянка", "Яйца"])
        XCTAssertTrue(today.allSatisfy { $0.mealType == .breakfast })
        XCTAssertEqual(today.reduce(0) { $0 + $1.kcal }, 450, accuracy: 0.001)
        XCTAssertEqual(try entries(on: day(-1), context).count, 3)
        XCTAssertFalse(context.hasChanges)
    }

    func testCopyWholeDayKeepsMealTypes() throws {
        let context = try makeContext()
        add(context, "Овсянка", .breakfast, at: day(-2), kcal: 300)
        add(context, "Плов", .lunch, at: day(-2, hour: 13), kcal: 540)
        try context.save()

        XCTAssertEqual(try MealCopyService.copy(nil, from: day(-2), to: day(0), in: context, now: day(0, hour: 20)), 2)

        let today = try entries(on: day(0), context)
        XCTAssertEqual(Set(today.map(\.mealType)), [.breakfast, .lunch])
    }

    func testCopyIntoPastDayUsesThatDay() throws {
        let context = try makeContext()
        add(context, "Плов", .lunch, at: day(-5, hour: 13), kcal: 540)
        try context.save()

        try MealCopyService.copy(.lunch, from: day(-5), to: day(-2), in: context, now: day(0, hour: 14))

        XCTAssertEqual(try entries(on: day(-2), context).map(\.name), ["Плов"])
        XCTAssertTrue(try entries(on: day(0), context).isEmpty)
    }

    func testCopyToSameDayOrFromEmptyDayDoesNothing() throws {
        let context = try makeContext()
        add(context, "Плов", .lunch, at: day(0, hour: 13), kcal: 540)
        try context.save()

        XCTAssertEqual(try MealCopyService.copy(.lunch, from: day(0), to: day(0), in: context), 0)
        XCTAssertEqual(try MealCopyService.copy(.dinner, from: day(-1), to: day(0), in: context), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MealEntry>()), 1)
    }
}
