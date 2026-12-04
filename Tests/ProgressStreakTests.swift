import XCTest
@testable import FitnessApp

/// Серия дней, календарь месяца и выводы за период.
final class ProgressStreakTests: XCTestCase {
    private let calendar = Calendar.current
    private lazy var today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 20))!

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    // MARK: - Серия

    func testCurrentStreakCountsConsecutiveDaysEndingToday() {
        let days: Set<Date> = [day(0), day(-1), day(-2), day(-4)]
        XCTAssertEqual(ProgressStreak.current(days: days, today: today), 3)
    }

    func testStreakStaysAliveUntilTodayIsLogged() {
        let days: Set<Date> = [day(-1), day(-2)]
        XCTAssertEqual(ProgressStreak.current(days: days, today: today), 2, "Сегодня ещё не записано — серия не обрывается")
        XCTAssertEqual(ProgressStreak.current(days: [day(-2)], today: today), 0, "Пропущен вчерашний день — серии нет")
        XCTAssertEqual(ProgressStreak.current(days: [], today: today), 0)
    }

    func testBestStreak() {
        let days: Set<Date> = [day(-10), day(-9), day(-8), day(-7), day(-3), day(-2), day(0)]
        XCTAssertEqual(ProgressStreak.best(days: days), 4)
        XCTAssertEqual(ProgressStreak.best(days: []), 0)
    }

    func testActiveDaysMergeSeveralEntriesPerDay() {
        let morning = calendar.date(byAdding: .hour, value: 8, to: day(0))!
        let evening = calendar.date(byAdding: .hour, value: 21, to: day(0))!
        XCTAssertEqual(ProgressStreak.activeDays([morning, evening, day(-1)]), [day(0), day(-1)])
        XCTAssertEqual(ProgressStreak.count(days: [day(0), day(-1), day(-8)], lastDays: 7, today: today), 2)
    }

    func testMonthGridStartsOnMonday() throws {
        // 1 декабря 2026 — вторник.
        let grid = ProgressStreak.monthGrid(containing: today)
        XCTAssertTrue(grid.allSatisfy { $0.count == 7 })
        XCTAssertNil(grid[0][0])
        let first = try XCTUnwrap(grid[0][1])
        XCTAssertEqual(calendar.component(.day, from: first), 1)
        XCTAssertEqual(grid.flatMap { $0 }.compactMap { $0 }.count, 31)
    }

    func testDaysText() {
        XCTAssertEqual(ProgressStreak.daysText(1), "1 день")
        XCTAssertEqual(ProgressStreak.daysText(3), "3 дня")
        XCTAssertEqual(ProgressStreak.daysText(5), "5 дней")
        XCTAssertEqual(ProgressStreak.daysText(11), "11 дней")
        XCTAssertEqual(ProgressStreak.daysText(21), "21 день")
        XCTAssertEqual(ProgressStreak.daysText(24), "24 дня")
    }

    // MARK: - Выводы

    private func input(
        goal: BodyGoal? = .lose,
        weightChange: Double? = nil,
        daysLogged: Int = 0,
        kcal: Double = 0,
        protein: Double = 0,
        workouts: Int = 0,
        previous: Int = 0,
        steps: Int? = nil
    ) -> ProgressInsightInput {
        var goals = Goals()
        goals.calories = 2500
        goals.protein = 180
        goals.stepsMin = 8000
        return ProgressInsightInput(
            periodDays: 30,
            goal: goal,
            weightChange: weightChange,
            nutrition: NutritionPeriodStats(daysLogged: daysLogged, averageKcal: kcal, averageProtein: protein),
            goals: goals,
            workouts: workouts,
            previousWorkouts: previous,
            averageSteps: steps
        )
    }

    func testNoDataGivesNoInsights() {
        XCTAssertTrue(ProgressInsights.make(input()).isEmpty)
    }

    func testWeightInsightFollowsGoal() {
        XCTAssertEqual(ProgressInsights.make(input(goal: .lose, weightChange: -1.2)).first?.kind, .good)
        XCTAssertEqual(ProgressInsights.make(input(goal: .lose, weightChange: 0.8)).first?.kind, .attention)
        XCTAssertEqual(ProgressInsights.make(input(goal: .gain, weightChange: 0.8)).first?.kind, .good)
        XCTAssertEqual(ProgressInsights.make(input(goal: .gain, weightChange: -0.5)).first?.kind, .attention)
        XCTAssertEqual(ProgressInsights.make(input(goal: .maintain, weightChange: 0.3)).first?.kind, .good)
    }

    func testNutritionInsights() {
        let close = ProgressInsights.make(input(daysLogged: 25, kcal: 2400, protein: 175))
        XCTAssertEqual(close.map(\.kind), [.good, .good])

        let over = ProgressInsights.make(input(daysLogged: 25, kcal: 3000, protein: 100))
        XCTAssertEqual(over.map(\.kind), [.attention, .attention])
        XCTAssertTrue(over[0].text.contains("500"))

        let sparse = ProgressInsights.make(input(daysLogged: 5, kcal: 2500, protein: 180))
        XCTAssertEqual(sparse.first?.kind, .info, "Мало дней с записями — сначала предупреждение")
    }

    func testWorkoutAndStepsInsights() {
        XCTAssertEqual(ProgressInsights.make(input(workouts: 10, previous: 6)).map(\.kind), [.good])
        XCTAssertEqual(ProgressInsights.make(input(workouts: 3, previous: 6)).map(\.kind), [.attention])
        XCTAssertEqual(ProgressInsights.make(input(steps: 9000)).map(\.kind), [.good])
        XCTAssertEqual(ProgressInsights.make(input(steps: 4000)).map(\.kind), [.attention])
    }
}
