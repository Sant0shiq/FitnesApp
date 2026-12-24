import Foundation

// «Система»: игровая прокачка по данным дневника. Только чтение: опыт, уровень, квесты и штрафы
// каждый раз пересчитываются из уже сохранённых записей, поэтому схема базы не меняется.
// Правка или удаление старой записи честно меняет итог (например, удалённая тренировка снимает опыт).

/// Итоги одного дня в простом виде (без SwiftData).
struct HunterDayInput: Equatable {
    var mealEntries = 0
    var protein: Double = 0
    var waterMl = 0
    var finishedWorkouts = 0
    var completedSets = 0
    var workoutMinutes = 0
    /// Сколько упражнений в этот день побили свой прошлый лучший вес.
    var newRecords = 0
    var weighed = false
    var steps = 0
    var cardioMinutes = 0

    var isEmpty: Bool {
        mealEntries == 0 && waterMl == 0 && finishedWorkouts == 0 && !weighed && steps == 0 && cardioMinutes == 0
    }
}

/// Настройки режима, которые влияют на расчёт.
struct HunterConfig: Equatable {
    /// С какого дня начисляются штрафы. Дни раньше дают только опыт.
    var startDate: Date
    /// Дни недели с тренировкой в ежедневном квесте (1 — воскресенье … 7 — суббота, как в Calendar).
    var trainingWeekdays: Set<Int> = [2, 4, 6]
    /// Дни на паузе (отдых, болезнь, режим выключен): без квестов и без штрафов. Начала дней.
    var pausedDays: Set<Date> = []
    var waterGoalMl = 3000
    var proteinGoal = 200
    var stepsGoal = 8000
    /// Опыт за срочные задания по дням (начала дней).
    var urgentXP: [Date: Int] = [:]
    /// Штрафное задание на следующий день после штрафа.
    var penaltyTasks = false
    /// Дни, когда штрафное задание выполнено.
    var penaltyTasksDone: Set<Date> = []
}

enum HunterQuestKind: String, CaseIterable, Identifiable {
    case workout, food, water, protein

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workout: return "Тренировка"
        case .food: return "Дневник еды"
        case .water: return "Вода"
        case .protein: return "Белок"
        }
    }

    var systemImage: String {
        switch self {
        case .workout: return "dumbbell.fill"
        case .food: return "fork.knife"
        case .water: return "drop.fill"
        case .protein: return "bolt.heart.fill"
        }
    }
}

/// Одна цель ежедневного квеста и её выполнение.
struct HunterQuest: Identifiable, Equatable {
    var id: String { kind.rawValue }
    let kind: HunterQuestKind
    let progress: Double
    let target: Double
    let unit: String

    var isDone: Bool { progress >= target }
    var fraction: Double { target > 0 ? min(1, progress / target) : 1 }

    var progressText: String {
        "\(Fmt.int(min(progress, target))) / \(Fmt.int(target)) \(unit)"
    }
}

/// Ранг охотника по уровню.
enum HunterRank: String, CaseIterable, Comparable {
    case e = "E", d = "D", c = "C", b = "B", a = "A", s = "S"

    /// Уровень, с которого начинается ранг.
    var minLevel: Int {
        switch self {
        case .e: return 1
        case .d: return 10
        case .c: return 20
        case .b: return 30
        case .a: return 40
        case .s: return 50
        }
    }

    static func of(level: Int) -> HunterRank {
        allCases.last { level >= $0.minLevel } ?? .e
    }

    static func < (lhs: HunterRank, rhs: HunterRank) -> Bool {
        lhs.minLevel < rhs.minLevel
    }
}

/// Событие журнала Системы: награда или штраф за день.
struct HunterEvent: Identifiable, Equatable {
    enum Kind: Equatable { case dayCleared, penalty, shieldUsed, shieldEarned, paused, sideQuest(String), boss }
    var id: String { "\(day.timeIntervalSinceReferenceDate)-\(kind)" }
    let day: Date
    let kind: Kind
    /// Изменение опыта (штраф — отрицательное).
    let xp: Int
    let text: String
}

/// Достижение (награда за веху). Открытые достижения остаются, даже если уровень потом упал.
struct HunterAchievement: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let unlocked: Bool
}

/// Характеристики охотника. Растут от записей и не падают от штрафов.
struct HunterStats: Equatable {
    var strength = 10
    var endurance = 10
    var discipline = 10
    var vitality = 10
}

/// Итог расчёта для экранов.
struct HunterProfile: Equatable {
    let totalXP: Int
    let level: Int
    let rank: HunterRank
    let title: String
    let xpIntoLevel: Int
    let xpForLevel: Int
    let stats: HunterStats
    let todayQuests: [HunterQuest]
    let todayPaused: Bool
    /// Дней подряд с полностью выполненным квестом (сегодня засчитывается, если уже выполнен).
    let questStreak: Int
    let bestQuestStreak: Int
    let shields: Int
    /// Свежие события сверху.
    let events: [HunterEvent]
    let achievements: [HunterAchievement]
    /// Побочные квесты и босс текущей недели.
    let weekQuests: [HunterSideQuest]
    let weekBoss: HunterBoss?
    /// Сегодня висит штрафное задание (вчера был штраф).
    var penaltyTaskToday = false

    var levelFraction: Double { xpForLevel > 0 ? Double(xpIntoLevel) / Double(xpForLevel) : 0 }
    var todayCleared: Bool { !todayPaused && !todayQuests.isEmpty && todayQuests.allSatisfy(\.isDone) }
}

enum HunterSystem {
    // MARK: - Правила (одно место, чтобы их было легко поправить)

    enum XP {
        static let workoutQuest = 50
        static let quest = 25
        static let dayCleared = 50
        static let finishedWorkout = 60
        static let perSet = 3
        static let setsCap = 30
        static let record = 40
        static let weighIn = 10
        static let steps = 20
        static let cardioPerTenMinutes = 5
        static let cardioCap = 30
        /// Штраф за каждую невыполненную цель квеста прошедшего дня.
        static let penaltyPerQuest = 40
        /// Дополнительный штраф, если в день не было ни одной записи.
        static let emptyDayPenalty = 40
    }

    /// Минимум приёмов пищи (записей еды) для квеста «Дневник еды».
    static let foodEntriesTarget = 3
    /// Доля цели по белку, которой хватает для квеста.
    static let proteinShare = 0.9
    /// Щит за каждые столько дней подряд с выполненным квестом.
    static let shieldEveryDays = 7
    static let maxShields = 3

    // MARK: - Уровни

    /// Сколько всего опыта нужно, чтобы достичь уровня: 2 — 100, 3 — 300, 10 — 4500, 50 — 122 500.
    static func xpToReach(level: Int) -> Int {
        let n = max(1, level)
        return 50 * n * (n - 1)
    }

    static func level(forXP xp: Int) -> Int {
        var level = 1
        while xpToReach(level: level + 1) <= xp { level += 1 }
        return level
    }

    static func title(level: Int) -> String {
        switch level {
        case ..<5: return "Пробуждённый"
        case ..<10: return "Новичок"
        case ..<20: return "Охотник ранга D"
        case ..<30: return "Охотник ранга C"
        case ..<40: return "Охотник ранга B"
        case ..<50: return "Охотник ранга A"
        case ..<70: return "Охотник ранга S"
        default: return "Национальный уровень"
        }
    }

    // MARK: - Квест дня

    static func quests(for day: Date, input: HunterDayInput, config: HunterConfig, calendar: Calendar = .current) -> [HunterQuest] {
        var list: [HunterQuest] = []
        if config.trainingWeekdays.contains(calendar.component(.weekday, from: day)) {
            list.append(HunterQuest(kind: .workout, progress: Double(min(input.finishedWorkouts, 1)), target: 1, unit: "трен."))
        }
        list.append(HunterQuest(kind: .food, progress: Double(input.mealEntries), target: Double(foodEntriesTarget), unit: "записи"))
        list.append(HunterQuest(kind: .water, progress: Double(input.waterMl), target: Double(max(1, config.waterGoalMl)), unit: "мл"))
        let proteinTarget = (Double(max(1, config.proteinGoal)) * proteinShare).rounded()
        list.append(HunterQuest(kind: .protein, progress: input.protein.rounded(), target: proteinTarget, unit: "г"))
        return list
    }

    /// Опыт за записи дня (без квестов и штрафов).
    static func activityXP(_ input: HunterDayInput, config: HunterConfig) -> Int {
        var xp = input.finishedWorkouts * XP.finishedWorkout
        xp += min(input.completedSets * XP.perSet, XP.setsCap * max(1, input.finishedWorkouts))
        xp += input.newRecords * XP.record
        if input.weighed { xp += XP.weighIn }
        if config.stepsGoal > 0 && input.steps >= config.stepsGoal { xp += XP.steps }
        xp += min(input.cardioMinutes / 10 * XP.cardioPerTenMinutes, XP.cardioCap)
        return xp
    }

    // MARK: - Расчёт

    /// Проходит все дни от первой записи (или начала режима) до сегодня и считает опыт, штрафы и награды.
    static func evaluate(days: [Date: HunterDayInput], workouts: [HunterInputBuilder.WorkoutItem] = [],
                         config: HunterConfig, today: Date = .now,
                         calendar: Calendar = .current) -> HunterProfile {
        let todayStart = calendar.startOfDay(for: today)
        let startDay = calendar.startOfDay(for: config.startDate)
        let byDay = Dictionary(days.map { (calendar.startOfDay(for: $0.key), $0.value) }, uniquingKeysWith: Self.merge)
        let paused = Set(config.pausedDays.map { calendar.startOfDay(for: $0) })
        let firstDay = min(byDay.keys.filter { $0 <= todayStart }.min() ?? todayStart, min(startDay, todayStart))

        // Побочные квесты и боссы: награда приходит в день выполнения, чтобы порядок со штрафами был честным.
        let weeks = HunterWeekly.weeks(from: firstDay, today: todayStart, days: byDay, workouts: workouts,
                                       config: config, calendar: calendar)
        var weeklyByDay: [Date: [HunterEvent]] = [:]
        var bossesDefeated = 0, sideQuestsDone = 0
        for week in weeks {
            for quest in week.sideQuests {
                guard let done = quest.completedOn else { continue }
                sideQuestsDone += 1
                weeklyByDay[done, default: []].append(HunterEvent(day: done, kind: .sideQuest(quest.kind.rawValue),
                                                                  xp: HunterWeekly.sideQuestXP,
                                                                  text: "Побочный квест: \(quest.title)"))
            }
            if let boss = week.boss, let done = boss.defeatedOn {
                bossesDefeated += 1
                weeklyByDay[done, default: []].append(HunterEvent(day: done, kind: .boss, xp: HunterWeekly.bossXP,
                                                                  text: "Босс повержен: \(boss.name)"))
            }
        }

        var xp = 0
        var events: [HunterEvent] = []
        var streak = 0, bestStreak = 0, shields = 0, cleanRun = 0
        var clearedDays = 0, proteinDays = 0, waterDays = 0
        var workouts = 0, records = 0, workoutMinutes = 0, cardioMinutes = 0, totalSteps = 0
        var maxLevel = 1
        var penaltyTaskDue = false
        var penaltyTaskToday = false
        let penaltyDone = Set(config.penaltyTasksDone.map { calendar.startOfDay(for: $0) })
        let urgentXP = Dictionary(config.urgentXP.map { (calendar.startOfDay(for: $0.key), $0.value) },
                                  uniquingKeysWith: +)

        var day = firstDay
        while day <= todayStart {
            let input = byDay[day] ?? HunterDayInput()
            let isToday = day == todayStart
            let enforced = day >= startDay
            xp += Self.activityXP(input, config: config)
            if let urgent = urgentXP[day], urgent > 0 {
                xp += urgent
                events.append(HunterEvent(day: day, kind: .sideQuest("urgent"), xp: urgent, text: "Срочные задания"))
            }
            // Штрафное задание за вчерашний штраф проверяется в конце этого дня.
            let taskDue = penaltyTaskDue
            penaltyTaskDue = false
            for event in weeklyByDay[day] ?? [] {
                xp += event.xp
                events.append(event)
            }
            workouts += input.finishedWorkouts
            records += input.newRecords
            workoutMinutes += input.workoutMinutes
            cardioMinutes += input.cardioMinutes
            totalSteps += input.steps

            if paused.contains(day) {
                if enforced { events.append(HunterEvent(day: day, kind: .paused, xp: 0, text: "Пауза: отдых или болезнь")) }
            } else {
                let quests = Self.quests(for: day, input: input, config: config, calendar: calendar)
                var dayXP = 0
                for quest in quests where quest.isDone {
                    dayXP += quest.kind == .workout ? XP.workoutQuest : XP.quest
                    if quest.kind == .protein { proteinDays += 1 }
                    if quest.kind == .water { waterDays += 1 }
                }
                let failed = quests.filter { !$0.isDone }.count
                if failed == 0 {
                    dayXP += XP.dayCleared
                    clearedDays += 1
                    streak += 1
                    cleanRun += 1
                    bestStreak = max(bestStreak, streak)
                    if enforced {
                        events.append(HunterEvent(day: day, kind: .dayCleared, xp: dayXP, text: "Квест дня выполнен"))
                    }
                    if cleanRun % shieldEveryDays == 0 && shields < maxShields && enforced {
                        shields += 1
                        events.append(HunterEvent(day: day, kind: .shieldEarned, xp: 0,
                                                  text: "Награда: щит за \(ProgressStreak.daysText(cleanRun)) подряд"))
                    }
                    xp += dayXP
                } else if isToday {
                    // Сегодня ещё не закончилось: опыт за уже выполненные цели виден сразу, штрафа нет.
                    xp += dayXP
                } else if enforced {
                    xp += dayXP
                    if shields > 0 {
                        shields -= 1
                        events.append(HunterEvent(day: day, kind: .shieldUsed, xp: 0,
                                                  text: "Щит принял штраф: не выполнено \(failed) из \(quests.count)"))
                        // Щит сохраняет серию, но не продлевает её.
                    } else {
                        let penalty = failed * XP.penaltyPerQuest + (input.isEmpty ? XP.emptyDayPenalty : 0)
                        let applied = min(penalty, xp)
                        xp -= applied
                        streak = 0
                        penaltyTaskDue = true
                        events.append(HunterEvent(day: day, kind: .penalty, xp: -applied,
                                                  text: input.isEmpty ? "Штраф: день без записей"
                                                      : "Штраф: не выполнено \(failed) из \(quests.count)"))
                    }
                    cleanRun = 0
                } else {
                    // До начала режима невыполненный квест просто не даёт бонуса.
                    xp += dayXP
                    streak = 0
                    cleanRun = 0
                }
            }
            if taskDue && config.penaltyTasks && enforced && !paused.contains(day) {
                if penaltyDone.contains(day) {
                    events.append(HunterEvent(day: day, kind: .sideQuest("penaltyTask"), xp: 0,
                                              text: "Штрафное задание выполнено"))
                } else if isToday {
                    penaltyTaskToday = true
                } else {
                    let applied = min(HunterUrgent.penaltyTaskMissXP, xp)
                    xp -= applied
                    events.append(HunterEvent(day: day, kind: .sideQuest("penaltyTaskMissed"), xp: -applied,
                                              text: "Штраф: не выполнено штрафное задание"))
                }
            }
            maxLevel = max(maxLevel, Self.level(forXP: xp))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        let todayInput = byDay[todayStart] ?? HunterDayInput()
        let todayQuests = Self.quests(for: todayStart, input: todayInput, config: config, calendar: calendar)
        let level = Self.level(forXP: xp)
        let floor = xpToReach(level: level)
        let stats = HunterStats(
            strength: 10 + records * 2 + workouts + bossesDefeated * 3,
            endurance: 10 + workoutMinutes / 30 + cardioMinutes / 20 + totalSteps / 50_000,
            discipline: 10 + clearedDays + bestStreak,
            vitality: 10 + proteinDays + waterDays / 2
        )
        return HunterProfile(
            totalXP: xp,
            level: level,
            rank: HunterRank.of(level: level),
            title: Self.title(level: level),
            xpIntoLevel: xp - floor,
            xpForLevel: xpToReach(level: level + 1) - floor,
            stats: stats,
            todayQuests: todayQuests,
            todayPaused: paused.contains(todayStart),
            questStreak: streak,
            bestQuestStreak: bestStreak,
            shields: shields,
            events: Array(events.reversed()),
            achievements: Self.achievements(workouts: workouts, records: records, bestStreak: bestStreak,
                                       clearedDays: clearedDays, waterDays: waterDays, level: maxLevel,
                                       bosses: bossesDefeated, sideQuests: sideQuestsDone),
            weekQuests: weeks.last?.sideQuests ?? [],
            weekBoss: weeks.last?.boss,
            penaltyTaskToday: penaltyTaskToday
        )
    }

    static func achievements(workouts: Int, records: Int, bestStreak: Int, clearedDays: Int,
                             waterDays: Int, level: Int, bosses: Int = 0, sideQuests: Int = 0) -> [HunterAchievement] {
        func item(_ id: String, _ title: String, _ detail: String, _ image: String, _ ok: Bool) -> HunterAchievement {
            HunterAchievement(id: id, title: title, detail: detail, systemImage: image, unlocked: ok)
        }
        return [
            item("first-workout", "Первая кровь", "Завершить первую тренировку", "figure.strengthtraining.traditional", workouts >= 1),
            item("workouts-10", "Завсегдатай подземелий", "10 тренировок", "dumbbell.fill", workouts >= 10),
            item("workouts-50", "Ветеран рейдов", "50 тренировок", "shield.lefthalf.filled", workouts >= 50),
            item("workouts-100", "Сотня рейдов", "100 тренировок", "crown.fill", workouts >= 100),
            item("record-1", "Предел сломан", "Первый личный рекорд", "arrow.up.forward.circle.fill", records >= 1),
            item("record-25", "Без потолка", "25 личных рекордов", "flame.fill", records >= 25),
            item("streak-7", "Железная воля", "7 дней подряд с квестом", "calendar.badge.checkmark", bestStreak >= 7),
            item("streak-30", "Месяц без пропуска", "30 дней подряд с квестом", "star.circle.fill", bestStreak >= 30),
            item("cleared-100", "Сотня квестов", "100 выполненных квестов дня", "checkmark.seal.fill", clearedDays >= 100),
            item("boss-1", "Охотник на боссов", "Победить первого босса недели", "bolt.shield.fill", bosses >= 1),
            item("boss-10", "Гроза подземелий", "Победить 10 боссов", "trophy.fill", bosses >= 10),
            item("side-20", "Искатель", "20 побочных квестов", "map.fill", sideQuests >= 20),
            item("water-30", "Источник", "30 дней с нормой воды", "drop.circle.fill", waterDays >= 30),
            item("rank-d", "Ранг D", "Достичь 10 уровня", "d.circle.fill", level >= HunterRank.d.minLevel),
            item("rank-c", "Ранг C", "Достичь 20 уровня", "c.circle.fill", level >= HunterRank.c.minLevel),
            item("rank-b", "Ранг B", "Достичь 30 уровня", "b.circle.fill", level >= HunterRank.b.minLevel),
            item("rank-a", "Ранг A", "Достичь 40 уровня", "a.circle.fill", level >= HunterRank.a.minLevel),
            item("rank-s", "Ранг S", "Достичь 50 уровня", "s.circle.fill", level >= HunterRank.s.minLevel),
        ]
    }

    private static func merge(_ a: HunterDayInput, _ b: HunterDayInput) -> HunterDayInput {
        var r = a
        r.mealEntries += b.mealEntries
        r.protein += b.protein
        r.waterMl += b.waterMl
        r.finishedWorkouts += b.finishedWorkouts
        r.completedSets += b.completedSets
        r.workoutMinutes += b.workoutMinutes
        r.newRecords += b.newRecords
        r.weighed = a.weighed || b.weighed
        r.steps = max(a.steps, b.steps)
        r.cardioMinutes += b.cardioMinutes
        return r
    }
}
