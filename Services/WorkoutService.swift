import Foundation
import OSLog
import SwiftData

/// Все действия с тренировками: начать, добавить/удалить подход, отметить, завершить, удалить.
///
/// Каждое действие сохраняется сразу и бросает ошибку, если SwiftData не смог сохранить.
/// Перед действием сохраняются уже введённые данные (вес, повторения), поэтому при ошибке
/// откатывается только само действие, а введённое пользователем не теряется.
enum WorkoutService {
    static let logger = Logger(subsystem: "com.fitnessapp.personaltracker", category: "workouts")

    /// Сохраняет несохранённые правки (например, введённый вес). Ошибка пишется в лог и пробрасывается.
    static func save(_ context: ModelContext, reason: String) throws {
        try DataStore.save(context, reason: reason)
    }

    /// Граница транзакции для каждого действия (см. `DataStore.commit`):
    /// при ошибке действия или сохранения в базе не остаётся частичного состояния.
    static func commit<T>(_ context: ModelContext, action: String, _ change: () throws -> T) throws -> T {
        try DataStore.commit(context, action: action, change)
    }

    /// Упражнение справочника по ключу.
    static func exercise(forKey key: String, in context: ModelContext) -> Exercise? {
        let descriptor = FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.key == key })
        return (try? context.fetch(descriptor))?.first
    }

    /// Создаёт тренировку по программе: упражнения и пустые подходы по плану.
    /// Веса не подставляются — прошлый результат показывается только подсказкой.
    @discardableResult
    static func startWorkout(program: WorkoutProgram, in context: ModelContext, now: Date = .now) throws -> Workout {
        // Справочник дополняется внутри той же транзакции: упражнения и тренировка
        // сохраняются вместе или вместе откатываются.
        return try commit(context, action: "start workout") {
            try ExerciseSeeder.insertMissing(in: context)

            let workout = Workout(date: now, templateCode: program.code, title: program.title)
            context.insert(workout)

            for (index, item) in program.exercises.enumerated() {
                guard let exercise = exercise(forKey: item.key, in: context) else { continue }
                let workoutExercise = WorkoutExercise(
                    snapshotOf: exercise,
                    position: index,
                    targetSets: item.sets,
                    repMin: item.repMin,
                    repMax: item.repMax
                )
                context.insert(workoutExercise)
                workoutExercise.exercise = exercise
                workoutExercise.workout = workout

                for number in 1...max(item.sets, 1) {
                    let set = WorkoutSet(setNumber: number)
                    context.insert(set)
                    set.workoutExercise = workoutExercise
                }
            }
            return workout
        }
    }

    /// «Добавить подход». Вес и повторения копируются из последнего подхода
    /// ЭТОЙ ЖЕ тренировки (если он есть), чтобы не вводить заново.
    static func addSet(to workoutExercise: WorkoutExercise, in context: ModelContext) throws {
        try commit(context, action: "add set") {
            let ordered = workoutExercise.orderedSets
            let last = ordered.last
            let set = WorkoutSet(
                setNumber: (last?.setNumber ?? 0) + 1,
                weight: last?.weight ?? 0,
                reps: last?.reps ?? 0,
                rir: last?.rir
            )
            context.insert(set)
            set.workoutExercise = workoutExercise
            // В уже завершённой тренировке (правка истории) новый подход сразу считается выполненным,
            // иначе он не попал бы в историю.
            if workoutExercise.workout?.isFinished == true {
                set.isCompleted = true
            }
        }
    }

    /// Удаляет подход и перенумеровывает оставшиеся (1, 2, 3…).
    /// Уже удалённый подход (например, повторное подтверждение) пропускается.
    static func deleteSet(_ set: WorkoutSet, in context: ModelContext) throws {
        guard !set.isDeleted, set.modelContext != nil else { return }
        try commit(context, action: "delete set") {
            let parent = set.workoutExercise
            context.delete(set)
            if let parent {
                renumber(parent)
            }
        }
    }

    /// Отметка «выполнен». Если следующий подход ещё пустой — в него переносится вес,
    /// чтобы не вводить его заново. Повторения не переносятся.
    static func toggleCompleted(_ set: WorkoutSet, in context: ModelContext) throws {
        try commit(context, action: "toggle set") {
            set.isCompleted.toggle()
            if set.isCompleted {
                set.completedAt = .now
                if let parent = set.workoutExercise,
                   let next = parent.orderedSets.first(where: { $0.setNumber > set.setNumber }),
                   next.weight == 0, next.reps == 0, !next.isCompleted {
                    next.weight = set.weight
                }
            }
        }
    }

    /// Невыполненные подходы с весом, но без повторений. При завершении они удаляются,
    /// поэтому экран заранее предупреждает о них, чтобы ничего не терялось молча.
    static func setsWithWeightButNoReps(in workout: Workout) -> [WorkoutSet] {
        workout.orderedExercises.flatMap { item in
            item.orderedSets.filter { !$0.isCompleted && $0.reps <= 0 && $0.weight > 0 }
        }
    }

    /// Завершает тренировку.
    /// - подходы с заполненными повторениями считаются выполненными;
    /// - пустые невыполненные подходы удаляются.
    static func finish(_ workout: Workout, in context: ModelContext, now: Date = .now) throws {
        try commit(context, action: "finish workout") {
            for item in workout.workoutExercises {
                for set in item.sets where !set.isDeleted {
                    if set.reps > 0 {
                        if !set.isCompleted {
                            set.isCompleted = true
                            set.completedAt = now
                        }
                    } else if !set.isCompleted {
                        context.delete(set)
                    }
                }
            }
            for item in workout.workoutExercises {
                renumber(item)
            }
            workout.isFinished = true
            workout.finishedAt = now
        }
    }

    /// Удаляет тренировку целиком (упражнения и подходы удаляются вместе с ней).
    static func delete(_ workout: Workout, in context: ModelContext) throws {
        guard !workout.isDeleted, workout.modelContext != nil else { return }
        try commit(context, action: "delete workout") {
            context.delete(workout)
        }
    }

    private static func renumber(_ workoutExercise: WorkoutExercise) {
        let remaining = workoutExercise.sets
            .filter { !$0.isDeleted }
            .sorted { $0.setNumber < $1.setNumber }
        for (index, set) in remaining.enumerated() where set.setNumber != index + 1 {
            set.setNumber = index + 1
        }
    }
}

// MARK: - «Мало времени / устал»

extension WorkoutService {
    /// Сколько подходов оставить в каждом упражнении облегчённой тренировки.
    static let shortSets = 2

    /// Сколько пустых подходов уберёт `shorten` (для текста подтверждения).
    static func setsRemovedByShortening(_ workout: Workout) -> Int {
        workout.orderedExercises.reduce(0) { $0 + removableSets($1).count }
    }

    /// Облегчает только ЭТУ тренировку: в каждом упражнении остаётся не больше двух подходов.
    /// Убираются только пустые запланированные подходы с конца; выполненные и заполненные не трогаются.
    /// Программа и история не меняются.
    static func shorten(_ workout: Workout, in context: ModelContext) throws {
        try commit(context, action: "shorten workout") {
            for item in workout.orderedExercises {
                for set in removableSets(item) {
                    context.delete(set)
                }
                item.targetSets = min(item.targetSets, shortSets)
                renumber(item)
            }
        }
    }

    private static func removableSets(_ item: WorkoutExercise) -> [WorkoutSet] {
        let ordered = item.sets.filter { !$0.isDeleted }.sorted { $0.setNumber < $1.setNumber }
        guard ordered.count > shortSets else { return [] }
        var removable: [WorkoutSet] = []
        for set in ordered.reversed() {
            guard ordered.count - removable.count > shortSets else { break }
            let empty = !set.isCompleted && set.reps == 0 && set.weight == 0
            guard empty else { break }
            removable.append(set)
        }
        return removable
    }
}
