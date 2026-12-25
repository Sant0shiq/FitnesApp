import Foundation
import SwiftData

/// Один подход из прошлого — обычная структура, не связанная с базой.
struct SetSnapshot: Identifiable, Hashable {
    let setNumber: Int
    let weight: Double
    let reps: Int
    let rir: Int?
    var id: Int { setNumber }
}

/// Прошлый результат упражнения.
struct PreviousResult {
    let date: Date
    let sets: [SetSnapshot]
    let targetSets: Int
    let repMax: Int

    /// Достигнута ли верхняя граница повторений во всех рабочих подходах.
    var reachedTop: Bool {
        ProgressionAdvisor.reachedTop(reps: sets.map(\.reps), targetSets: targetSets, repMax: repMax)
    }
}

/// Поиск прошлых результатов.
enum WorkoutHistory {
    /// Последний результат этого упражнения в ЗАВЕРШЁННОЙ тренировке до указанной даты.
    /// Поиск идёт по постоянному ключу упражнения, поэтому работает и после переименования,
    /// и между программами (например, «Бицепс» в B и в C — одно упражнение).
    static func previousResult(
        forKey key: String,
        before date: Date,
        excluding workout: Workout,
        in context: ModelContext
    ) -> PreviousResult? {
        let descriptor = FetchDescriptor<WorkoutExercise>(
            predicate: #Predicate<WorkoutExercise> { $0.exerciseKey == key }
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        let currentID = workout.persistentModelID

        let matching = candidates.filter { item in
            guard let parent = item.workout,
                  parent.isFinished,
                  parent.persistentModelID != currentID,
                  parent.date < date
            else { return false }
            return !item.completedSets.isEmpty
        }
        guard let best = matching.max(by: {
            ($0.workout?.date ?? .distantPast) < ($1.workout?.date ?? .distantPast)
        }), let bestDate = best.workout?.date else { return nil }

        let sets = best.completedSets.map {
            SetSnapshot(setNumber: $0.setNumber, weight: $0.weight, reps: $0.reps, rir: $0.rir)
        }
        return PreviousResult(date: bestDate, sets: sets, targetSets: best.targetSets, repMax: best.repMax)
    }
}

/// Простая подсказка о прогрессии. Ничего не меняет сама — только советует.
enum ProgressionAdvisor {
    static let hintText = "Можно попробовать увеличить вес на следующей тренировке"

    /// true, если выполнено не меньше запланированных подходов
    /// и в каждом выполненном подходе повторений не меньше верхней границы.
    static func reachedTop(reps: [Int], targetSets: Int, repMax: Int) -> Bool {
        guard targetSets > 0, repMax > 0, reps.count >= targetSets else { return false }
        return reps.allSatisfy { $0 >= repMax }
    }

    /// Шаг веса для следующей тренировки: ноги — 5, лёгкие веса (до 20) — 1, остальное — 2,5.
    static func weightStep(topWeight: Double, muscleGroup: String) -> Double {
        if topWeight < 20 { return 1 }
        return muscleGroup.localizedCaseInsensitiveContains("Ног") ? 5 : 2.5
    }

    /// Конкретный совет на сегодня по прошлому результату (двойная прогрессия:
    /// сначала повторения до верхней границы, потом вес). Ничего не подставляет само.
    static func tip(for previous: PreviousResult, repMin: Int, muscleGroup: String, unit: String,
                    fuel: FuelState = .unknown) -> String? {
        let reps = previous.sets.map(\.reps)
        guard !reps.isEmpty else { return nil }
        let top = previous.sets.map(\.weight).max() ?? 0
        let lower = max(1, min(repMin, previous.repMax))
        if fuel == .lowFuel {
            let sets = max(1, previous.targetSets - 1)
            guard top > 0 else {
                return "Разгрузка: \(sets) подх. по \(lower) повторений, без отказа"
            }
            let light = deloadWeight(top: top, muscleGroup: muscleGroup)
            return "Разгрузка из-за дефицита: \(Fmt.compact(light)) \(unit) × \(previous.repMax), \(sets) подх., без отказа"
        }
        if top <= 0 {
            return previous.reachedTop
                ? "Сегодня добавь повторение в каждом подходе или возьми отягощение"
                : "Сегодня цель — \(previous.repMax) повторений во всех подходах"
        }
        let weight = "\(Fmt.compact(top)) \(unit)"
        let next = top + weightStep(topWeight: top, muscleGroup: muscleGroup)
        if previous.reachedTop {
            if fuel == .deficit {
                return "Попробуй \(Fmt.compact(next)) \(unit) × \(lower). Ты в дефиците: если тяжело, оставь \(weight)"
            }
            return "Сегодня попробуй \(Fmt.compact(next)) \(unit) × \(lower)"
        }
        if fuel == .surplus, nearTop(previous) {
            return "Ты в профиците и почти у верхней границы — попробуй \(Fmt.compact(next)) \(unit) × \(lower)"
        }
        if reps.contains(where: { $0 < lower }) {
            return "Оставь \(weight) и добери до \(lower)–\(previous.repMax) повторений"
        }
        return "Оставь \(weight) и добавь по повторению, цель — \(previous.repMax) во всех подходах"
    }

    /// Вес для разгрузки: примерно на 10% легче, округлён до шага снаряда.
    static func deloadWeight(top: Double, muscleGroup: String) -> Double {
        let step = weightStep(topWeight: top, muscleGroup: muscleGroup)
        let light = (top * (1 - TrainingFuel.deloadShare) / step).rounded() * step
        return max(step, min(light, top - step))
    }

    /// Все плановые подходы сделаны, и в каждом не больше чем на 1 повтор ниже верхней границы.
    static func nearTop(_ previous: PreviousResult) -> Bool {
        let reps = previous.sets.map(\.reps)
        guard previous.targetSets > 0, previous.repMax > 1, reps.count >= previous.targetSets else { return false }
        return reps.allSatisfy { $0 >= previous.repMax - 1 }
    }

    /// Совет на сегодня — прибавить вес (для цвета подсказки).
    static func suggestsIncrease(_ previous: PreviousResult, fuel: FuelState) -> Bool {
        guard fuel != .lowFuel else { return false }
        return previous.reachedTop || (fuel == .surplus && nearTop(previous) && (previous.sets.map(\.weight).max() ?? 0) > 0)
    }

    static func reachedTop(_ workoutExercise: WorkoutExercise) -> Bool {
        reachedTop(
            reps: workoutExercise.completedSets.map(\.reps),
            targetSets: workoutExercise.targetSets,
            repMax: workoutExercise.repMax
        )
    }
}

extension Fmt {
    /// «100 кг × 8 · RIR 2», без веса — «× 15».
    static func setLine(weight: Double, reps: Int, rir: Int?, unit: String) -> String {
        var text = weight > 0 ? "\(compact(weight)) \(unit) × \(reps)" : "× \(reps)"
        if let rir {
            text += " · RIR \(rir)"
        }
        return text
    }
}
