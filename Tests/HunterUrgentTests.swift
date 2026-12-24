import XCTest
@testable import FitnessApp

/// Срочные задания днём, штрафное задание и штрафной подъём.
final class HunterUrgentTests: XCTestCase {
    private let calendar = Calendar.current
    private lazy var today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 20))!

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    private var fullDay: HunterDayInput { HunterDayInput(mealEntries: 3, protein: 180, waterMl: 3000) }

    private func config(start: Int, penaltyTasks: Bool = true, done: Set<Date> = [], urgent: [Date: Int] = [:]) -> HunterConfig {
        HunterConfig(startDate: day(start), trainingWeekdays: [], pausedDays: [],
                     waterGoalMl: 3000, proteinGoal: 200, stepsGoal: 8000,
                     urgentXP: urgent, penaltyTasks: penaltyTasks, penaltyTasksDone: done)
    }

    private func defaults() -> UserDefaults {
        let name = "HunterUrgentTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: - Расписание

    func testSlotsAreStableInsideWindowAndSpaced() {
        let slots = HunterUrgent.slots(for: today, window: 10...19)
        XCTAssertEqual(slots, HunterUrgent.slots(for: today, window: 10...19))
        XCTAssertEqual(slots.count, HunterUrgent.perDay)
        XCTAssertEqual(Set(slots.map(\.task.id)).count, slots.count)
        for slot in slots {
            let hour = calendar.component(.hour, from: slot.time)
            XCTAssertTrue((10...19).contains(hour))
            XCTAssertTrue(calendar.isDate(slot.time, inSameDayAs: today))
        }
        for (a, b) in zip(slots, slots.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b.time.timeIntervalSince(a.time), Double(HunterUrgent.minGapMinutes * 60))
        }
    }

    func testDifferentDaysGetDifferentSchedules() {
        let a = HunterUrgent.slots(for: day(0), window: 10...19).map(\.task.id)
        let b = HunterUrgent.slots(for: day(1), window: 10...19).map(\.task.id)
        let c = HunterUrgent.slots(for: day(2), window: 10...19).map(\.task.id)
        XCTAssertFalse(a == b && b == c)
    }

    func testNarrowWindowGivesFewerTasks() {
        XCTAssertEqual(HunterUrgent.slots(for: today, window: 12...15).count, 2)
    }

    func testWindowIsClamped() {
        let store = defaults()
        HunterUrgent.setWindow(start: 3, end: 4, store)
        XCTAssertEqual(HunterUrgent.window(store), 6...8)
    }

    // MARK: - Выполнение

    func testMarkDoneOnlyAfterTimeAndSameDay() {
        let store = defaults()
        let slot = HunterUrgent.slots(for: today, window: 10...19)[0]
        XCTAssertFalse(HunterUrgent.markDone(slot, now: slot.time.addingTimeInterval(-60), store))
        XCTAssertFalse(HunterUrgent.markDone(slot, now: day(1).addingTimeInterval(3600), store))
        XCTAssertTrue(HunterUrgent.markDone(slot, now: slot.time.addingTimeInterval(60), store))
        XCTAssertTrue(HunterUrgent.isDone(slot, store))
    }

    func testUrgentXPGoesIntoProfile() {
        let slots = HunterUrgent.slots(for: day(-1), window: 10...19)
        let done = Set(slots.prefix(2).map(\.id))
        let byDay = HunterUrgent.xpByDay(from: day(-3), to: today, window: 10...19, done: done)
        let expected = slots.prefix(2).reduce(0) { $0 + $1.task.xp }
        XCTAssertEqual(byDay, [day(-1): expected])

        let base = HunterSystem.evaluate(days: [day(-1): fullDay], config: config(start: -1), today: today)
        let with = HunterSystem.evaluate(days: [day(-1): fullDay], config: config(start: -1, urgent: byDay), today: today)
        XCTAssertEqual(with.totalXP - base.totalXP, expected)
    }

    // MARK: - Штрафное задание

    func testPenaltyGivesTaskForNextDay() {
        // Вчера пусто → штраф, сегодня висит штрафное задание.
        let profile = HunterSystem.evaluate(days: [day(-2): fullDay], config: config(start: -2), today: today)
        XCTAssertTrue(profile.penaltyTaskToday)
        let off = HunterSystem.evaluate(days: [day(-2): fullDay], config: config(start: -2, penaltyTasks: false), today: today)
        XCTAssertFalse(off.penaltyTaskToday)
    }

    func testMissedPenaltyTaskCostsXPAndDoneOneDoesNot() {
        // День -3 выполнен, -2 провален, -1 — штрафное задание.
        let days = [day(-3): fullDay, day(-1): fullDay]
        let missed = HunterSystem.evaluate(days: days, config: config(start: -3), today: today)
        let done = HunterSystem.evaluate(days: days, config: config(start: -3, done: [day(-1)]), today: today)
        XCTAssertEqual(done.totalXP - missed.totalXP, HunterUrgent.penaltyTaskMissXP)
        XCTAssertTrue(missed.events.contains { $0.text == "Штраф: не выполнено штрафное задание" })
        XCTAssertTrue(done.events.contains { $0.text == "Штрафное задание выполнено" })
        XCTAssertFalse(done.penaltyTaskToday)
    }

    func testNoPenaltyTaskWithoutPenalty() {
        let profile = HunterSystem.evaluate(days: [day(-1): fullDay], config: config(start: -1), today: today)
        XCTAssertFalse(profile.penaltyTaskToday)
    }

    // MARK: - Уведомления

    func testWakeNeededOnlyWhenQuestOpenAndNoShield() {
        let open = HunterSystem.evaluate(days: [:], config: config(start: 0), today: today)
        XCTAssertTrue(HunterAlerts.needsWake(profile: open, systemEnabled: true, penaltyEnabled: true))
        XCTAssertFalse(HunterAlerts.needsWake(profile: open, systemEnabled: true, penaltyEnabled: false))
        XCTAssertFalse(HunterAlerts.needsWake(profile: open, systemEnabled: false, penaltyEnabled: true))
        let cleared = HunterSystem.evaluate(days: [day(0): fullDay], config: config(start: 0), today: today)
        XCTAssertFalse(HunterAlerts.needsWake(profile: cleared, systemEnabled: true, penaltyEnabled: true))
    }

    func testWakeIsFiveNextMorning() {
        let wake = HunterUrgent.nextWakeDate(after: today)!
        XCTAssertEqual(calendar.component(.hour, from: wake), 7)
        XCTAssertTrue(calendar.isDate(wake, inSameDayAs: day(1)))
    }

    func testUpcomingUrgentSkipsPastAndPausedToday() {
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today)!
        let upcoming = HunterAlerts.upcomingUrgent(now: noon, window: 10...19, todayPaused: false)
        XCTAssertTrue(upcoming.allSatisfy { $0.time > noon })
        XCTAssertTrue(upcoming.contains { calendar.isDate($0.day, inSameDayAs: day(2)) })
        let paused = HunterAlerts.upcomingUrgent(now: noon, window: 10...19, todayPaused: true)
        XCTAssertFalse(paused.contains { calendar.isDate($0.day, inSameDayAs: today) })
        XCTAssertLessThanOrEqual(upcoming.count, HunterUrgent.perDay * HunterAlerts.daysAhead)
    }

    func testNotificationsThatOpenSystem() {
        XCTAssertTrue(NotificationRouter.opensSystem(HunterAlerts.urgentPrefix + "abc"))
        XCTAssertTrue(NotificationRouter.opensSystem(HunterAlerts.wakeID))
        XCTAssertTrue(NotificationRouter.opensSystem(HunterAlerts.warningID))
        XCTAssertFalse(NotificationRouter.opensSystem("water-reminder-10"))
    }
}
