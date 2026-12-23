import Foundation

/// Одна тренировка упражнения в простом виде (без SwiftData), для блока «Сила» на «Прогрессе».
struct StrengthPoint: Equatable {
    let date: Date
    /// Лучшая оценка разового максимума за тренировку; 0 — оценить нельзя (много повторений, без веса).
    let estimatedMax: Double
    /// Самый тяжёлый подход.
    let topWeight: Double
    let topReps: Int
}

/// Строка блока «Сила»: упражнение, рекорд и изменение за период.
struct StrengthRow: Identifiable, Equatable {
    var id: String { key }
    let key: String
    let name: String
    let unit: String
    /// Все тренировки упражнения, от старых к новым.
    let points: [StrengthPoint]
    /// Тренировки внутри выбранного периода, от старых к новым.
    let periodPoints: [StrengthPoint]

    /// Значение для графика и сравнения: оценка максимума, а если её нет — рабочий вес.
    static func value(_ point: StrengthPoint) -> Double {
        point.estimatedMax > 0 ? point.estimatedMax : point.topWeight
    }

    /// Лучший подход за всё время: самый тяжёлый, при равном весе — с большим числом повторений.
    var best: StrengthPoint? {
        points.max { ($0.topWeight, $0.topReps) < ($1.topWeight, $1.topReps) }
    }

    /// Изменение за период в процентах: последняя тренировка периода против первой.
    /// nil — в периоде меньше двух тренировок или нет веса.
    var periodChangePercent: Double? {
        guard periodPoints.count >= 2,
              let first = periodPoints.first, let last = periodPoints.last else { return nil }
        let from = Self.value(first), to = Self.value(last)
        guard from > 0 else { return nil }
        return (to - from) / from * 100
    }
}

/// Блок «Сила»: самые частые упражнения и их прогресс. Только чтение, без AI.
enum StrengthProgress {
    /// Сколько упражнений показывать.
    static let limit = 5

    struct Item {
        let date: Date
        let key: String
        let name: String
        let unit: String
        /// Выполненные подходы: вес и повторения.
        let sets: [(weight: Double, reps: Int)]
    }

    /// Самые частые упражнения (по числу тренировок, затем по свежести), только с весом.
    /// Упражнения без веса (подтягивания, планка) не попадают: для них график веса не имеет смысла.
    static func rows(_ items: [Item], since start: Date, limit: Int = limit) -> [StrengthRow] {
        var byKey: [String: [Item]] = [:]
        for item in items where !item.key.isEmpty && !item.sets.isEmpty {
            byKey[item.key, default: []].append(item)
        }
        let rows: [StrengthRow] = byKey.compactMap { key, list in
            let sorted = list.sorted { $0.date < $1.date }
            let points = sorted.map { item -> StrengthPoint in
                let top = item.sets.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }!
                let estimate = item.sets.map { ExerciseHistory.estimatedOneRepMax(weight: $0.weight, reps: $0.reps) }.max() ?? 0
                return StrengthPoint(date: item.date, estimatedMax: estimate, topWeight: top.weight, topReps: top.reps)
            }
            guard points.contains(where: { $0.topWeight > 0 }), let last = sorted.last else { return nil }
            return StrengthRow(
                key: key,
                name: last.name,
                unit: last.unit,
                points: points,
                periodPoints: points.filter { $0.date >= start }
            )
        }
        return rows
            .sorted {
                if $0.points.count != $1.points.count { return $0.points.count > $1.points.count }
                return ($0.points.last?.date ?? .distantPast) > ($1.points.last?.date ?? .distantPast)
            }
            .prefix(limit)
            .map { $0 }
    }

    /// Из завершённых тренировок.
    static func items(from workouts: [Workout]) -> [Item] {
        workouts.filter(\.isFinished).flatMap { workout in
            workout.orderedExercises.map { exercise in
                Item(
                    date: workout.date,
                    key: exercise.exerciseKey,
                    name: exercise.exerciseName,
                    unit: exercise.unit,
                    sets: exercise.completedSets.map { ($0.weight, $0.reps) }
                )
            }
        }
    }

    /// «+5 %», «−2 %», «0 %».
    static func changeText(_ percent: Double) -> String {
        let rounded = Int(percent.rounded())
        if rounded > 0 { return "+\(rounded) %" }
        if rounded < 0 { return "−\(-rounded) %" }
        return "0 %"
    }
}
