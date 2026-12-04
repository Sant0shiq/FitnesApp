import XCTest
@testable import FitnessApp

/// Неделя на вкладке «Прогресс»: дни, средние, разбор.
@MainActor
final class WeekSummaryTests: XCTestCase {
    private let calendar = Calendar.current
    /// Понедельник, 30 ноября 2026.
    private lazy var monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30))!

    private func at(_ dayOffset: Int, _ hour: Int = 12) -> Date {
        let day = calendar.date(byAdding: .day, value: dayOffset, to: monday)!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private func meal(_ dayOffset: Int, kcal: Double, protein: Double = 30) -> MealEntry {
        MealEntry(date: at(dayOffset), mealType: .lunch, name: "Еда", grams: 100,
                  nutrition: NutritionValues(kcal: kcal, protein: protein, fat: 10, carbs: 50))
    }

    private var goals: Goals {
        var goals = Goals()
        goals.calories = 2000
        goals.protein = 150
        goals.waterMl = 2000
        return goals
    }

    func testWeekStartsOnMonday() {
        let friday = at(4)
        XCTAssertEqual(WeekSummary.weekStart(for: friday), monday)
        XCTAssertEqual(WeekSummary.weekStart(for: at(6, 23)), monday, "Воскресенье — та же неделя")
    }

    func testDaysAndAverages() {
        let workout = Workout(date: at(2), templateCode: "A", title: "A")
        workout.isFinished = true
        let summary = WeekSummary.make(
            weekStart: monday,
            meals: [meal(0, kcal: 1500), meal(0, kcal: 500), meal(1, kcal: 2600), meal(7, kcal: 9999)],
            workouts: [workout],
            water: [WaterEntry(date: at(0), milliliters: 2000), WaterEntry(date: at(1), milliliters: 500)],
            weights: [],
            goals: goals
        )

        XCTAssertEqual(summary.days.count, 7)
        XCTAssertEqual(summary.days[0].kcal, 2000)
        XCTAssertEqual(summary.days[1].kcal, 2600)
        XCTAssertEqual(summary.foodDays.count, 2, "Следующая неделя не попадает")
        XCTAssertEqual(summary.averageKcal ?? 0, 2300, accuracy: 0.001)
        XCTAssertEqual(summary.daysOnTarget, 1)
        XCTAssertEqual(summary.workouts, 1)
        XCTAssertEqual(summary.waterGoalDays, 1)
    }

    func testReport() {
        let weights = [WeightEntry(date: at(-3), weight: 112), WeightEntry(date: at(2), weight: 111)]
        let summary = WeekSummary.make(
            weekStart: monday, meals: [meal(0, kcal: 2050)], workouts: [], water: [], weights: weights, goals: goals
        )
        let report = summary.report
        XCTAssertTrue(report[0].hasPrefix("Калории: в среднем 2"))
        XCTAssertTrue(report.contains("Тренировок на этой неделе не было."))
        XCTAssertTrue(report.contains { $0.hasPrefix("Вес:") && $0.contains("−1") })

        let empty = WeekSummary.make(weekStart: monday, meals: [], workouts: [], water: [], weights: [], goals: goals)
        XCTAssertEqual(empty.report.first, "Еда за неделю не записана.")
        XCTAssertNil(empty.averageKcal)
    }
}
