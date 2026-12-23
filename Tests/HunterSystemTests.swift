import XCTest
@testable import FitnessApp

/// «Система»: уровни, квест дня, штрафы, щиты, пауза и сбор данных из дневника.
final class HunterSystemTests: XCTestCase {
    private let calendar = Calendar.current
    private lazy var today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 20))!

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    /// Квест без тренировки: 3 записи еды, белок 180 из 200, вода 3000.
    private var fullDay: HunterDayInput {
        HunterDayInput(mealEntries: 3, protein: 180, waterMl: 3000)
    }

    private func config(start: Int, training: Set<Int> = [], paused: Set<Date> = []) -> HunterConfig {
        HunterConfig(startDate: day(start), trainingWeekdays: training, pausedDays: paused,
                     waterGoalMl: 3000, proteinGoal: 200, stepsGoal: 8000)
    }

    private let clearedDayXP = HunterSystem.XP.quest * 3 + HunterSystem.XP.dayCleared

    // MARK: - Уровни и ранги

    func testLevelCurveAndRanks() {
        XCTAssertEqual(HunterSystem.xpToReach(level: 1), 0)
        XCTAssertEqual(HunterSystem.xpToReach(level: 2), 100)
        XCTAssertEqual(HunterSystem.level(forXP: 99), 1)
        XCTAssertEqual(HunterSystem.level(forXP: 100), 2)
        XCTAssertEqual(HunterSystem.level(forXP: 4500), 10)
        XCTAssertEqual(HunterRank.of(level: 9), .e)
        XCTAssertEqual(HunterRank.of(level: 10), .d)
        XCTAssertEqual(HunterRank.of(level: 50), .s)
        XCTAssertEqual(HunterRank.of(level: 120), .s)
    }

    // MARK: - Квест и награды

    func testClearedDayGivesQuestXPAndBonus() {
        let profile = HunterSystem.evaluate(days: [day(-1): fullDay], config: config(start: -1), today: today)
        XCTAssertEqual(profile.totalXP, clearedDayXP)
        XCTAssertEqual(profile.level, 2)
        XCTAssertEqual(profile.questStreak, 1)
        XCTAssertEqual(profile.events.first?.kind, .dayCleared)
    }

    func testWorkoutDayAddsWorkoutQuest() {
        let weekday = calendar.component(.weekday, from: day(-1))
        var input = fullDay
        let noWorkout = HunterSystem.evaluate(days: [day(-1): input], config: config(start: -1, training: [weekday]), today: today)
        XCTAssertEqual(noWorkout.events.first?.kind, .penalty, "В день тренировки без тренировки квест провален")
        XCTAssertEqual(noWorkout.events.first?.xp, -HunterSystem.XP.penaltyPerQuest)

        input.finishedWorkouts = 1
        input.completedSets = 12
        let withWorkout = HunterSystem.evaluate(days: [day(-1): input], config: config(start: -1, training: [weekday]), today: today)
        let expected = HunterSystem.XP.finishedWorkout + HunterSystem.XP.setsCap + HunterSystem.XP.workoutQuest + clearedDayXP
        XCTAssertEqual(withWorkout.totalXP, expected)
    }

    // MARK: - Штрафы

    func testMissedDayTakesXPAndResetsStreak() {
        var strong = fullDay
        strong.finishedWorkouts = 1
        strong.completedSets = 10
        let profile = HunterSystem.evaluate(days: [day(-2): strong], config: config(start: -2), today: today)
        let earned = HunterSystem.XP.finishedWorkout + 30 + clearedDayXP
        let penalty = 3 * HunterSystem.XP.penaltyPerQuest + HunterSystem.XP.emptyDayPenalty
        XCTAssertEqual(profile.totalXP, earned - penalty)
        XCTAssertEqual(profile.questStreak, 0)
        XCTAssertEqual(profile.events.first?.kind, .penalty)
        XCTAssertEqual(profile.events.first?.xp, -penalty)
    }

    func testXPNeverGoesBelowZero() {
        let profile = HunterSystem.evaluate(days: [:], config: config(start: -3), today: today)
        XCTAssertEqual(profile.totalXP, 0)
        XCTAssertEqual(profile.level, 1)
        XCTAssertTrue(profile.events.allSatisfy { $0.xp == 0 }, "Списать можно только то, что есть")
    }

    func testDaysBeforeStartAndTodayAreNotPenalized() {
        let beforeStart = HunterSystem.evaluate(days: [day(-2): fullDay], config: config(start: 0), today: today)
        XCTAssertEqual(beforeStart.totalXP, clearedDayXP, "Пустой вчерашний день до начала режима без штрафа")
        XCTAssertFalse(beforeStart.events.contains { $0.kind == .penalty })

        let partialToday = HunterSystem.evaluate(days: [day(0): HunterDayInput(mealEntries: 3)], config: config(start: -0), today: today)
        XCTAssertEqual(partialToday.totalXP, HunterSystem.XP.quest, "Сегодня видно опыт за уже выполненную цель")
        XCTAssertFalse(partialToday.todayCleared)
        XCTAssertEqual(partialToday.todayQuests.count, 3)
    }

    func testPausedDayHasNoQuestAndNoPenalty() {
        let profile = HunterSystem.evaluate(days: [day(-2): fullDay], config: config(start: -2, paused: [day(-1)]), today: today)
        XCTAssertEqual(profile.totalXP, clearedDayXP)
        XCTAssertEqual(profile.questStreak, 1, "Пауза не обрывает серию")
        XCTAssertTrue(profile.events.contains { $0.kind == .paused })
    }

    func testShieldAbsorbsPenaltyAfterSevenClearedDays() {
        var days: [Date: HunterDayInput] = [:]
        for offset in -8 ... -2 { days[day(offset)] = fullDay }
        let profile = HunterSystem.evaluate(days: days, config: config(start: -8), today: today)
        XCTAssertEqual(profile.totalXP, clearedDayXP * 7, "Щит принял штраф за вчера")
        XCTAssertEqual(profile.shields, 0)
        XCTAssertEqual(profile.questStreak, 7)
        XCTAssertEqual(profile.events.first?.kind, .shieldUsed)
        XCTAssertTrue(profile.events.contains { $0.kind == .shieldEarned })
    }

    func testAchievementsUnlock() {
        var input = fullDay
        input.finishedWorkouts = 1
        input.newRecords = 1
        let profile = HunterSystem.evaluate(days: [day(-1): input], config: config(start: -1), today: today)
        let unlocked = Set(profile.achievements.filter(\.unlocked).map(\.id))
        XCTAssertTrue(unlocked.contains("first-workout"))
        XCTAssertTrue(unlocked.contains("record-1"))
        XCTAssertFalse(unlocked.contains("rank-d"))
    }

    // MARK: - Сбор данных

    func testBuilderCountsRecordsOnlyAboveEarlierBest() {
        let first = HunterInputBuilder.WorkoutItem(date: day(-3), minutes: 50, completedSets: 9, topWeights: ["bench": 80, "squat": 100])
        let second = HunterInputBuilder.WorkoutItem(date: day(-1), minutes: 40, completedSets: 8, topWeights: ["bench": 82.5, "squat": 100])
        let days = HunterInputBuilder.days(
            meals: [(day(-1), 30), (day(-1), 40)],
            water: [(day(-1), 250), (day(-1), 500)],
            workouts: [second, first],
            weighIns: [day(-1)],
            activity: []
        )
        XCTAssertEqual(days[day(-3)]?.newRecords, 0, "Первая тренировка упражнения — не рекорд")
        XCTAssertEqual(days[day(-1)]?.newRecords, 1)
        XCTAssertEqual(days[day(-1)]?.mealEntries, 2)
        XCTAssertEqual(days[day(-1)]?.protein, 70)
        XCTAssertEqual(days[day(-1)]?.waterMl, 750)
        XCTAssertEqual(days[day(-1)]?.weighed, true)
        XCTAssertEqual(days[day(-1)]?.workoutMinutes, 40)
    }

    // MARK: - Настройки

    func testDisablingPausesDaysUntilReenabled() throws {
        let suite = "HunterSystemTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertTrue(HunterSettings.isEnabled(defaults))
        HunterSettings.setEnabled(false, now: day(-3), defaults)
        XCTAssertFalse(HunterSettings.isEnabled(defaults))
        HunterSettings.setEnabled(true, now: today, defaults)
        XCTAssertTrue(HunterSettings.isEnabled(defaults))
        XCTAssertEqual(HunterSettings.pausedDays(defaults), [day(-3), day(-2), day(-1)])

        HunterSettings.setPausedToday(true, now: today, defaults)
        XCTAssertTrue(HunterSettings.pausedDays(defaults).contains(day(0)))
        HunterSettings.setPausedToday(false, now: today, defaults)
        XCTAssertFalse(HunterSettings.pausedDays(defaults).contains(day(0)))
    }
}
