import Foundation

/// Побочный квест недели. Необязательный: за выполнение награда, за провал штрафа нет.
struct HunterSideQuest: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case threeWorkouts, waterDays, newExercise, foodWeek }
    var id: String { kind.rawValue }
    let kind: Kind
    let progress: Int
    let target: Int
    /// День, когда квест выполнен; nil — ещё нет.
    let completedOn: Date?

    var isDone: Bool { completedOn != nil }

    var title: String {
        switch kind {
        case .threeWorkouts: return "Три рейда"
        case .waterDays: return "Источник силы"
        case .newExercise: return "Неизведанное подземелье"
        case .foodWeek: return "Летописец"
        }
    }

    var detail: String {
        switch kind {
        case .threeWorkouts: return "3 тренировки за неделю"
        case .waterDays: return "5 дней с нормой воды"
        case .newExercise: return "Упражнение, которого раньше не было"
        case .foodWeek: return "Квест «Дневник еды» все 7 дней"
        }
    }

    var systemImage: String {
        switch kind {
        case .threeWorkouts: return "figure.strengthtraining.traditional"
        case .waterDays: return "drop.fill"
        case .newExercise: return "sparkles"
        case .foodWeek: return "book.closed.fill"
        }
    }
}

/// Босс недели: самое частое упражнение с весом. Победа — побить свой лучший подход.
struct HunterBoss: Equatable {
    let exerciseKey: String
    let name: String
    let unit: String
    let bestWeight: Double
    let bestReps: Int
    let defeatedOn: Date?

    var isDefeated: Bool { defeatedOn != nil }

    var targetText: String {
        "больше \(Fmt.number(bestWeight)) \(unit) или \(Fmt.number(bestWeight)) \(unit) × \(bestReps + 1)"
    }
}

/// Итог недели для расчёта.
struct HunterWeek: Equatable {
    let start: Date
    let sideQuests: [HunterSideQuest]
    let boss: HunterBoss?
}

enum HunterWeekly {
    static let sideQuestXP = 100
    static let bossXP = 200
    static let workoutsTarget = 3
    static let waterDaysTarget = 5
    /// Сколько прошлых тренировок упражнения нужно, чтобы оно стало боссом.
    static let bossMinSessions = 2

    static func weekCalendar(_ calendar: Calendar) -> Calendar {
        var cal = calendar
        cal.firstWeekday = 2
        return cal
    }

    static func weekStart(of date: Date, calendar: Calendar = .current) -> Date {
        let cal = weekCalendar(calendar)
        return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    /// Все недели от `firstDay` до недели `today`.
    static func weeks(from firstDay: Date, today: Date, days: [Date: HunterDayInput],
                      workouts: [HunterInputBuilder.WorkoutItem], config: HunterConfig,
                      calendar: Calendar = .current) -> [HunterWeek] {
        let todayStart = calendar.startOfDay(for: today)
        var start = weekStart(of: firstDay, calendar: calendar)
        let sorted = workouts.sorted { $0.date < $1.date }
        var result: [HunterWeek] = []
        while start <= todayStart {
            guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { break }
            result.append(week(start: start, end: end, today: todayStart, days: days, workouts: sorted,
                               config: config, calendar: calendar))
            start = end
        }
        return result
    }

    static func week(start: Date, end: Date, today: Date, days: [Date: HunterDayInput],
                     workouts: [HunterInputBuilder.WorkoutItem], config: HunterConfig,
                     calendar: Calendar = .current) -> HunterWeek {
        let before = workouts.filter { $0.date < start }
        let inWeek = workouts.filter { $0.date >= start && $0.date < end && $0.date < calendar.date(byAdding: .day, value: 1, to: today)! }
        var weekDays: [Date] = []
        var day = start
        while day < end && day <= today {
            weekDays.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        // Три рейда.
        let third = inWeek.count >= workoutsTarget ? calendar.startOfDay(for: inWeek[workoutsTarget - 1].date) : nil
        // Источник силы.
        let waterGoal = max(1, config.waterGoalMl)
        let waterDays = weekDays.filter { (days[$0]?.waterMl ?? 0) >= waterGoal }
        let fifthWater = waterDays.count >= waterDaysTarget ? waterDays[waterDaysTarget - 1] : nil
        // Неизведанное подземелье.
        var known = Set(before.flatMap(\.exerciseKeys))
        var newOn: Date?
        for workout in inWeek {
            if !workout.exerciseKeys.subtracting(known).isEmpty, !known.isEmpty {
                newOn = calendar.startOfDay(for: workout.date)
                break
            }
            known.formUnion(workout.exerciseKeys)
        }
        // Летописец: квест еды все 7 дней (засчитывается в воскресенье).
        let foodDays = weekDays.filter { (days[$0]?.mealEntries ?? 0) >= HunterSystem.foodEntriesTarget }.count
        let foodDone = foodDays >= 7 ? weekDays.last : nil

        let sideQuests = [
            HunterSideQuest(kind: .threeWorkouts, progress: min(inWeek.count, workoutsTarget), target: workoutsTarget, completedOn: third),
            HunterSideQuest(kind: .waterDays, progress: min(waterDays.count, waterDaysTarget), target: waterDaysTarget, completedOn: fifthWater),
            HunterSideQuest(kind: .newExercise, progress: newOn == nil ? 0 : 1, target: 1, completedOn: newOn),
            HunterSideQuest(kind: .foodWeek, progress: foodDays, target: 7, completedOn: foodDone),
        ]
        return HunterWeek(start: start, sideQuests: sideQuests, boss: boss(before: before, inWeek: inWeek, calendar: calendar))
    }

    /// Босс недели по тренировкам до её начала и попытки внутри недели.
    static func boss(before: [HunterInputBuilder.WorkoutItem], inWeek: [HunterInputBuilder.WorkoutItem],
                     calendar: Calendar = .current) -> HunterBoss? {
        var sessions: [String: (count: Int, last: Date)] = [:]
        var best: [String: (weight: Double, reps: Int)] = [:]
        var names: [String: String] = [:]
        var units: [String: String] = [:]
        for workout in before {
            for (key, weight) in workout.topWeights {
                let reps = workout.topReps[key] ?? 0
                let current = sessions[key]
                sessions[key] = ((current?.count ?? 0) + 1, max(current?.last ?? workout.date, workout.date))
                if let previous = best[key] {
                    if weight > previous.weight || (weight == previous.weight && reps > previous.reps) {
                        best[key] = (weight, reps)
                    }
                } else {
                    best[key] = (weight, reps)
                }
                if let name = workout.names[key] { names[key] = name }
                if let unit = workout.units[key] { units[key] = unit }
            }
        }
        guard let key = sessions.filter({ $0.value.count >= bossMinSessions })
            .max(by: { ($0.value.count, $0.value.last) < ($1.value.count, $1.value.last) })?.key,
              let target = best[key] else { return nil }
        let defeat = inWeek.first { workout in
            guard let weight = workout.topWeights[key] else { return false }
            let reps = workout.topReps[key] ?? 0
            return weight > target.weight || (weight == target.weight && reps > target.reps)
        }
        return HunterBoss(exerciseKey: key, name: names[key] ?? key, unit: units[key] ?? "кг",
                          bestWeight: target.weight, bestReps: target.reps,
                          defeatedOn: defeat.map { calendar.startOfDay(for: $0.date) })
    }
}
