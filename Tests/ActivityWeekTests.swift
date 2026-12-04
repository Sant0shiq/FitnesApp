import XCTest
import SwiftData
@testable import FitnessApp

/// График активности на главной: 7 дней, минуты тренировок и кардио, шаги, ккал по приёмам пищи.
@MainActor
final class ActivityWeekTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        return c
    }

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testSevenDaysEndingAtSelectedDay() throws {
        let context = try makeContext()
        let done = Workout(date: date(4, 9), templateCode: "A", title: "Ноги")
        done.finishedAt = date(4, 10, 5)
        let forgotten = Workout(date: date(3, 18), templateCode: "B", title: "Спина")
        forgotten.finishedAt = date(4, 2)
        let unfinished = Workout(date: date(2, 18), templateCode: "C", title: "Грудь")
        let old = Workout(date: date(20, 9), templateCode: "A", title: "Не в неделе")
        [done, forgotten, unfinished, old].forEach(context.insert)
        let walk = DailyActivity(day: date(4, 0), steps: 8500, activeKcal: 420, cardioMinutes: 20)
        context.insert(walk)

        let week = ActivityWeek.make(endingAt: date(4, 15), workouts: [done, forgotten, unfinished, old], activity: [walk], calendar: calendar)

        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.first?.day, calendar.date(byAdding: .day, value: -6, to: date(4, 0)))
        XCTAssertEqual(week.last?.day, date(4, 0))
        XCTAssertEqual(week.last?.activeMinutes, 65 + 20)
        XCTAssertEqual(week.last?.steps, 8500)
        XCTAssertEqual(week.last?.activeKcal, 420)
        XCTAssertEqual(week[5].activeMinutes, ActivityWeek.maxWorkoutMinutes, "забытая тренировка обрезается")
        XCTAssertEqual(week[4].activeMinutes, 0)
        XCTAssertTrue(week[4].hasWorkout, "незавершённая тренировка отмечается, но минут не даёт")
        XCTAssertFalse(ActivityWeek.isEmpty(week))
        XCTAssertTrue(ActivityWeek.isEmpty(ActivityWeek.make(endingAt: date(4, 15), workouts: [], activity: [], calendar: calendar)))
    }

    func testKcalByMealType() throws {
        let context = try makeContext()
        let meals = [
            MealEntry(mealType: .breakfast, name: "Омлет", grams: 200, nutrition: NutritionValues(kcal: 250, protein: 18, fat: 18, carbs: 3)),
            MealEntry(mealType: .breakfast, name: "Кофе", grams: 200, nutrition: NutritionValues(kcal: 40, protein: 1, fat: 1, carbs: 6)),
            MealEntry(mealType: .dinner, name: "Плов", grams: 300, nutrition: NutritionValues(kcal: 600, protein: 20, fat: 25, carbs: 70))
        ]
        meals.forEach(context.insert)
        let byType = ActivityWeek.kcalByMealType(meals)
        XCTAssertEqual(byType[.breakfast], 290)
        XCTAssertEqual(byType[.dinner], 600)
        XCTAssertNil(byType[.lunch])
    }
}
