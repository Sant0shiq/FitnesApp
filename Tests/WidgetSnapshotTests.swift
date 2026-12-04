import XCTest
@testable import FitnessApp

/// Сводка для виджета: подсчёт за день, новый день, запись и чтение файла.
final class WidgetSnapshotTests: XCTestCase {
    private let calendar = Calendar.current

    private func at(_ dayOffset: Int, _ hour: Int) -> Date {
        let today = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .hour, value: dayOffset * 24 + hour, to: today)!
    }

    func testSnapshotCountsOnlyThisDay() {
        let meals = [
            MealEntry(date: at(0, 9), mealType: .breakfast, name: "Каша", grams: 200, nutrition: NutritionValues(kcal: 300, protein: 10, fat: 5, carbs: 50)),
            MealEntry(date: at(0, 13), mealType: .lunch, name: "Плов", grams: 300, nutrition: NutritionValues(kcal: 600, protein: 20, fat: 25, carbs: 70)),
            MealEntry(date: at(-1, 20), mealType: .dinner, name: "Вчера", grams: 100, nutrition: NutritionValues(kcal: 999, protein: 0, fat: 0, carbs: 0))
        ]
        var goals = Goals()
        goals.calories = 2500
        let snapshot = WidgetBridge.snapshot(meals: meals, water: [], goals: goals, day: at(0, 15), now: at(0, 15))
        XCTAssertEqual(snapshot.day, calendar.startOfDay(for: .now))
        XCTAssertEqual(snapshot.kcal, 900, accuracy: 0.01)
        XCTAssertEqual(snapshot.protein, 30, accuracy: 0.01)
        XCTAssertEqual(snapshot.kcalGoal, 2500)
        XCTAssertEqual(snapshot.kcalLeft, 1600, accuracy: 0.01)
        XCTAssertEqual(snapshot.waterMl, 0)
    }

    func testNewDayResetsEatenButKeepsGoals() {
        let snapshot = WidgetBridge.snapshot(
            meals: [MealEntry(date: at(0, 9), mealType: .breakfast, name: "Каша", grams: 200, nutrition: NutritionValues(kcal: 300, protein: 10, fat: 5, carbs: 50))],
            water: [], goals: Goals(), day: at(0, 10)
        )
        let tomorrow = snapshot.forDay(calendar.startOfDay(for: at(1, 1)))
        XCTAssertEqual(tomorrow.kcal, 0)
        XCTAssertEqual(tomorrow.kcalGoal, snapshot.kcalGoal)
        XCTAssertEqual(snapshot.forDay(snapshot.day), snapshot)
    }

    func testFractionIsClamped() {
        XCTAssertEqual(WidgetSnapshot.fraction(50, of: 100), 0.5, accuracy: 0.001)
        XCTAssertEqual(WidgetSnapshot.fraction(500, of: 100), 1)
        XCTAssertEqual(WidgetSnapshot.fraction(-5, of: 100), 0)
        XCTAssertEqual(WidgetSnapshot.fraction(10, of: 0), 0)
    }

    func testSaveAndLoadRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("widget-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let snapshot = WidgetBridge.snapshot(meals: [], water: [], goals: Goals(), day: .now, now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertTrue(snapshot.save(to: directory))
        XCTAssertEqual(WidgetSnapshot.load(from: directory), snapshot)
        XCTAssertNil(WidgetSnapshot.load(from: nil))
        XCTAssertFalse(snapshot.save(to: nil))
    }
}
