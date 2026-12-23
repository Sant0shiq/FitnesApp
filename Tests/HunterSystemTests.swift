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
        // 15–20.12 — шесть дней с водой в одной неделе: побочный квест «Источник силы» тоже выполнен.
        XCTAssertEqual(profile.totalXP, clearedDayXP * 7 + HunterWeekly.sideQuestXP, "Щит принял штраф за вчера")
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

    // MARK: - Неделя: побочные квесты и босс

    private func workout(_ offset: Int, _ sets: [String: (Double, Int)]) -> HunterInputBuilder.WorkoutItem {
        HunterInputBuilder.WorkoutItem(
            date: calendar.date(byAdding: .hour, value: 18, to: day(offset))!, minutes: 45, completedSets: 9,
            topWeights: sets.mapValues { $0.0 }, topReps: sets.mapValues { $0.1 },
            names: Dictionary(uniqueKeysWithValues: sets.keys.map { ($0, $0 == "bench" ? "Жим лёжа" : $0) }),
            units: sets.mapValues { _ in "кг" }, exerciseKeys: Set(sets.keys))
    }

    func testWeekStartsOnMonday() {
        // 23.12.2026 — среда, неделя начинается 21.12.
        XCTAssertEqual(HunterWeekly.weekStart(of: today), day(-2))
    }

    func testSideQuestsCompleteOnTheDayGoalIsReached() {
        let workouts = [workout(-2, ["bench": (80, 5)]), workout(-1, ["bench": (80, 5)]), workout(0, ["bench": (80, 5)])]
        var days: [Date: HunterDayInput] = [:]
        for offset in -2...0 { days[day(offset)] = HunterDayInput(waterMl: 3000) }
        let week = HunterWeekly.week(start: day(-2), end: day(5), today: day(0), days: days, workouts: workouts, config: config(start: 0))
        let byKind = Dictionary(uniqueKeysWithValues: week.sideQuests.map { ($0.kind, $0) })
        XCTAssertEqual(byKind[.threeWorkouts]?.completedOn, day(0))
        XCTAssertEqual(byKind[.waterDays]?.progress, 3)
        XCTAssertFalse(byKind[.waterDays]?.isDone ?? true)
        XCTAssertFalse(byKind[.foodWeek]?.isDone ?? true)
    }

    func testNewExerciseQuestNeedsAnExerciseNotDoneBefore() {
        let before = workout(-9, ["bench": (80, 5)])
        let same = HunterWeekly.week(start: day(-2), end: day(5), today: day(0), days: [:],
                                     workouts: [before, workout(-1, ["bench": (80, 5)])], config: config(start: 0))
        XCTAssertFalse(same.sideQuests.first { $0.kind == .newExercise }?.isDone ?? true)
        let fresh = HunterWeekly.week(start: day(-2), end: day(5), today: day(0), days: [:],
                                      workouts: [before, workout(-1, ["squat": (100, 5)])], config: config(start: 0))
        XCTAssertEqual(fresh.sideQuests.first { $0.kind == .newExercise }?.completedOn, day(-1))
    }

    func testBossIsMostFrequentExerciseAndFallsToABetterSet() throws {
        let history = [workout(-10, ["bench": (80, 5), "squat": (100, 5)]), workout(-8, ["bench": (80, 6)])]
        let tie = HunterWeekly.week(start: day(-2), end: day(5), today: day(0), days: [:],
                                    workouts: history + [workout(-1, ["bench": (80, 6)])], config: config(start: 0))
        let boss = try XCTUnwrap(tie.boss)
        XCTAssertEqual(boss.name, "Жим лёжа")
        XCTAssertEqual(boss.bestWeight, 80)
        XCTAssertEqual(boss.bestReps, 6)
        XCTAssertFalse(boss.isDefeated, "Повторить рекорд мало — нужно побить")

        let win = HunterWeekly.week(start: day(-2), end: day(5), today: day(0), days: [:],
                                    workouts: history + [workout(-1, ["bench": (80, 7)])], config: config(start: 0))
        XCTAssertEqual(win.boss?.defeatedOn, day(-1))
    }

    func testNoBossWithoutEnoughHistory() {
        let week = HunterWeekly.week(start: day(-2), end: day(5), today: day(0), days: [:],
                                     workouts: [workout(-9, ["bench": (80, 5)])], config: config(start: 0))
        XCTAssertNil(week.boss)
    }

    func testEvaluateAddsBossRewardAndAchievement() {
        let workouts = [workout(-10, ["bench": (80, 5)]), workout(-8, ["bench": (80, 6)]), workout(-1, ["bench": (82.5, 5)])]
        let days = HunterInputBuilder.days(meals: [], water: [], workouts: workouts, weighIns: [], activity: [])
        let profile = HunterSystem.evaluate(days: days, workouts: workouts, config: config(start: 0), today: today)
        XCTAssertTrue(profile.events.contains { $0.kind == .boss && $0.xp == HunterWeekly.bossXP })
        XCTAssertEqual(profile.weekBoss?.isDefeated, true)
        XCTAssertTrue(profile.achievements.contains { $0.id == "boss-1" && $0.unlocked })
    }
}
