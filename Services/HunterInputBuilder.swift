import Foundation

/// Собирает итоги дней для «Системы» из записей дневника. Только чтение.
enum HunterInputBuilder {
    struct WorkoutItem {
        let date: Date
        let minutes: Int
        let completedSets: Int
        /// Лучший вес по каждому упражнению в этой тренировке.
        let topWeights: [String: Double]
        /// Больше всего повторений с лучшим весом.
        var topReps: [String: Int] = [:]
        var names: [String: String] = [:]
        var units: [String: String] = [:]
        /// Все упражнения с выполненными подходами, в том числе без веса.
        var exerciseKeys: Set<String> = []
    }

    static func workoutItems(from workouts: [Workout]) -> [WorkoutItem] {
        workouts.filter(\.isFinished).map { workout in
            var top: [String: Double] = [:]
            var reps: [String: Int] = [:]
            var names: [String: String] = [:]
            var units: [String: String] = [:]
            var keys: Set<String> = []
            for exercise in workout.workoutExercises {
                let key = exercise.exerciseKey
                let sets = exercise.completedSets.filter { $0.reps > 0 }
                guard !sets.isEmpty else { continue }
                keys.insert(key)
                names[key] = exercise.exerciseName
                units[key] = exercise.unit
                let best = sets.map(\.weight).max() ?? 0
                guard best > 0, best >= (top[key] ?? 0) else { continue }
                let bestReps = sets.filter { $0.weight == best }.map(\.reps).max() ?? 0
                reps[key] = best == top[key] ? max(reps[key] ?? 0, bestReps) : bestReps
                top[key] = best
            }
            return WorkoutItem(date: workout.date, minutes: workout.durationMinutes ?? 0,
                               completedSets: workout.completedSetsCount, topWeights: top,
                               topReps: reps, names: names, units: units, exerciseKeys: keys)
        }
    }

    static func days(meals: [(date: Date, protein: Double)],
                     water: [(date: Date, ml: Int)],
                     workouts: [WorkoutItem],
                     weighIns: [Date],
                     activity: [(day: Date, steps: Int, cardioMinutes: Int)],
                     calendar: Calendar = .current) -> [Date: HunterDayInput] {
        var result: [Date: HunterDayInput] = [:]
        func edit(_ date: Date, _ change: (inout HunterDayInput) -> Void) {
            let key = calendar.startOfDay(for: date)
            var value = result[key] ?? HunterDayInput()
            change(&value)
            result[key] = value
        }
        for meal in meals {
            edit(meal.date) { $0.mealEntries += 1; $0.protein += meal.protein }
        }
        for item in water {
            edit(item.date) { $0.waterMl += item.ml }
        }
        for date in weighIns {
            edit(date) { $0.weighed = true }
        }
        for item in activity {
            edit(item.day) { $0.steps = max($0.steps, item.steps); $0.cardioMinutes += item.cardioMinutes }
        }
        // Рекорд — вес выше прошлого лучшего по упражнению. Первая тренировка упражнения рекордом не считается.
        var best: [String: Double] = [:]
        for workout in workouts.sorted(by: { $0.date < $1.date }) {
            var records = 0
            for (key, weight) in workout.topWeights {
                if let previous = best[key], weight > previous { records += 1 }
                best[key] = max(best[key] ?? 0, weight)
            }
            edit(workout.date) {
                $0.finishedWorkouts += 1
                $0.completedSets += workout.completedSets
                $0.workoutMinutes += workout.minutes
                $0.newRecords += records
            }
        }
        return result
    }
}
