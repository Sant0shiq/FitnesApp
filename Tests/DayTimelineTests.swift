import XCTest
@testable import FitnessApp

/// Хронология дня на главном экране и еженедельное напоминание о весе.
@MainActor
final class DayTimelineTests: XCTestCase {
    private let calendar = Calendar.current
    private lazy var day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4))!

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    private func meal(_ name: String, _ type: MealType, _ hour: Int, kcal: Double) -> MealEntry {
        MealEntry(date: at(hour), mealType: type, name: name, grams: 100,
                  nutrition: NutritionValues(kcal: kcal, protein: 10, fat: 5, carbs: 20))
    }

    func testMealsAreGroupedByTypeAndSortedByTime() {
        let meals = [
            meal("Плов", .lunch, 13, kcal: 500),
            meal("Яйцо варёное", .breakfast, 7, kcal: 78),
            meal("Кофе растворимый", .breakfast, 8, kcal: 24),
            meal("Яйцо варёное", .breakfast, 8, kcal: 78)
        ]
        let items = DayTimeline.items(meals: meals, workouts: [], water: [])

        XCTAssertEqual(items.map(\.title), ["Завтрак", "Обед"])
        XCTAssertEqual(items[0].time, at(7))
        XCTAssertEqual(items[0].subtitle, "Яйцо варёное • Кофе растворимый", "Повтор названия не дублируется")
        XCTAssertEqual(items[0].nutrition?.kcal ?? 0, 180, accuracy: 0.001)
        XCTAssertEqual(items[0].kind, .meal(.breakfast))
    }

    func testWorkoutAndWaterJoinTimeline() {
        let workout = Workout(date: at(10), templateCode: "A", title: "Тренировка A")
        let water = [WaterEntry(date: at(9), milliliters: 250), WaterEntry(date: at(15), milliliters: 500)]
        let items = DayTimeline.items(meals: [meal("Овсянка", .breakfast, 8, kcal: 300)], workouts: [workout], water: water)

        XCTAssertEqual(items.map(\.kind), [.meal(.breakfast), .workout, .water])
        XCTAssertEqual(items[1].title, "Тренировка A")
        XCTAssertTrue(items[1].subtitle.hasPrefix("идёт"))
        XCTAssertEqual(items[2].subtitle, "750 мл · 2 раза")
        XCTAssertEqual(items[2].time, at(15))
    }

    func testEmptyDay() {
        XCTAssertTrue(DayTimeline.items(meals: [], workouts: [], water: []).isEmpty)
    }

    func testNamesAndTimesText() {
        XCTAssertEqual(DayTimeline.namesText(["А", "Б", "В", "Г", "Д"]), "А • Б • В и ещё 2")
        XCTAssertEqual(DayTimeline.timesText(1), "1 раз")
        XCTAssertEqual(DayTimeline.timesText(3), "3 раза")
        XCTAssertEqual(DayTimeline.timesText(12), "12 раз")
    }

    func testWeeklyWeightReminderTrigger() {
        let trigger = WeightReminder.trigger(weekday: 2, hour: 8, minute: 30)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.weekday, 2)
        XCTAssertEqual(trigger.dateComponents.hour, 8)
        XCTAssertEqual(trigger.dateComponents.minute, 30)
        XCTAssertEqual(WeightReminder.weekdays.first?.title, "Понедельник")
        XCTAssertEqual(WeightReminder.weekdays.count, 7)
    }
}
