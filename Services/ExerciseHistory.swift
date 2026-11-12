import Foundation
import SwiftData

/// Одно выполнение упражнения в завершённой тренировке — обычная структура, не связанная с базой.
struct ExerciseSession: Identifiable, Hashable {
    /// Порядковый номер в списке (0 — самая свежая тренировка).
    let id: Int
    let date: Date
    let workoutTitle: String
    /// Только выполненные подходы, по порядку номеров.
    let sets: [SetSnapshot]

    /// Самый тяжёлый подход; при равном весе — тот, где больше повторений.
    var topSet: SetSnapshot? {
        sets.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
    }

    /// Лучшая оценка разового максимума за тренировку (0, если оценить нельзя).
    var bestEstimatedMax: Double {
        sets.map { ExerciseHistory.estimatedOneRepMax(weight: $0.weight, reps: $0.reps) }.max() ?? 0
    }

    /// Объём: сумма «вес × повторения» по всем подходам.
    var volume: Double {
        sets.reduce(0) { $0 + $1.weight * Double($1.reps) }
    }
}

/// Рекорды упражнения за всю историю.
struct ExerciseHistorySummary: Equatable {
    let sessionsCount: Int
    /// Самый тяжёлый подход за всё время.
    let bestWeight: Double
    let bestWeightReps: Int
    let bestWeightDate: Date
    /// Лучшая оценка разового максимума; nil, если ни один подход оценить нельзя.
    let bestEstimatedMax: Double?
    let bestEstimatedMaxDate: Date?
}

/// История одного упражнения по всем завершённым тренировкам. Только чтение.
enum ExerciseHistory {
    /// Больше этого числа повторений оценка разового максимума слишком неточна.
    static let maxRepsForEstimate = 12

    /// Оценка разового максимума по формуле Эпли: вес × (1 + повторения / 30).
    /// Это приблизительная оценка, а не измерение. Возвращает 0, если оценить нельзя:
    /// нет веса, нет повторений или повторений больше `maxRepsForEstimate`.
    static func estimatedOneRepMax(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps >= 1, reps <= maxRepsForEstimate else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(reps) / 30)
    }

    /// Все выполнения упражнения в завершённых тренировках, от новых к старым.
    /// Поиск по постоянному ключу: работает после переименования и между программами.
    /// Тренировки без выполненных подходов этого упражнения не попадают в список.
    static func sessions(forKey key: String, in context: ModelContext) throws -> [ExerciseSession] {
        let descriptor = FetchDescriptor<WorkoutExercise>(
            predicate: #Predicate<WorkoutExercise> { $0.exerciseKey == key }
        )
        typealias Row = (date: Date, title: String, sets: [SetSnapshot])
        let rows: [Row] = try context.fetch(descriptor).compactMap { item -> Row? in
            guard let workout = item.workout, workout.isFinished else { return nil }
            let sets = item.completedSets.map {
                SetSnapshot(setNumber: $0.setNumber, weight: $0.weight, reps: $0.reps, rir: $0.rir)
            }
            guard !sets.isEmpty else { return nil }
            return (workout.date, workout.title, sets)
        }
        return rows
            .sorted { $0.date > $1.date }
            .enumerated()
            .map { ExerciseSession(id: $0.offset, date: $0.element.date, workoutTitle: $0.element.title, sets: $0.element.sets) }
    }

    /// Рекорды по списку выполнений. nil, если выполнений нет.
    /// При одинаковом результате рекордом считается более ранняя тренировка.
    static func summary(of sessions: [ExerciseSession]) -> ExerciseHistorySummary? {
        let oldestFirst = sessions.sorted { $0.date < $1.date }
        var best: (set: SetSnapshot, date: Date)?
        var bestMax: (value: Double, date: Date)?

        for session in oldestFirst {
            if let top = session.topSet {
                if let current = best {
                    if (top.weight, top.reps) > (current.set.weight, current.set.reps) {
                        best = (top, session.date)
                    }
                } else {
                    best = (top, session.date)
                }
            }
            let estimate = session.bestEstimatedMax
            if estimate > 0, estimate > (bestMax?.value ?? 0) {
                bestMax = (estimate, session.date)
            }
        }

        guard let best else { return nil }
        return ExerciseHistorySummary(
            sessionsCount: sessions.count,
            bestWeight: best.set.weight,
            bestWeightReps: best.set.reps,
            bestWeightDate: best.date,
            bestEstimatedMax: bestMax?.value,
            bestEstimatedMaxDate: bestMax?.date
        )
    }
}
