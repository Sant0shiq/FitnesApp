import Foundation
import SwiftData

/// Все действия с тренировками: начать, добавить/удалить подход, отметить, завершить, удалить.
enum WorkoutService {
    /// Упражнение справочника по ключу.
    static func exercise(forKey key: String, in context: ModelContext) -> Exercise? {
        let descriptor = FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.key == key })
        return (try? context.fetch(descriptor))?.first
    }

    /// Создаёт тренировку по программе: упражнения и пустые подходы по плану.
    /// Веса не подставляются — прошлый результат показывается только подсказкой.
    @discardableResult
    static func startWorkout(program: WorkoutProgram, in context: ModelContext, now: Date = .now) -> Workout {
        ExerciseSeeder.seedIfNeeded(in: context)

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
        try? context.save()
        return workout
    }

    /// «Добавить подход». Вес и повторения копируются из последнего подхода
    /// ЭТОЙ ЖЕ тренировки (если он есть), чтобы не вводить заново.
    static func addSet(to workoutExercise: WorkoutExercise, in context: ModelContext) {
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
        try? context.save()
    }

    /// Удаляет подход и перенумеровывает оставшиеся (1, 2, 3…).
    static func deleteSet(_ set: WorkoutSet, in context: ModelContext) {
        let parent = set.workoutExercise
        context.delete(set)
        if let parent {
            renumber(parent)
        }
        try? context.save()
    }

    /// Отметка «выполнен». Если следующий подход ещё пустой — в него переносится вес,
    /// чтобы не вводить его заново. Повторения не переносятся.
    static func toggleCompleted(_ set: WorkoutSet, in context: ModelContext) {
        set.isCompleted.toggle()
        if set.isCompleted {
            set.completedAt = .now
            if let parent = set.workoutExercise,
               let next = parent.orderedSets.first(where: { $0.setNumber > set.setNumber }),
               next.weight == 0, next.reps == 0, !next.isCompleted {
                next.weight = set.weight
            }
        }
        try? context.save()
    }

    /// Завершает тренировку.
    /// - подходы с заполненными повторениями считаются выполненными;
    /// - пустые невыполненные подходы удаляются.
    static func finish(_ workout: Workout, in context: ModelContext, now: Date = .now) {
        for item in workout.workoutExercises {
            for set in item.sets {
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
        try? context.save()
        for item in workout.workoutExercises {
            renumber(item)
        }
        workout.isFinished = true
        workout.finishedAt = now
        try? context.save()
    }

    /// Удаляет тренировку целиком (упражнения и подходы удаляются вместе с ней).
    static func delete(_ workout: Workout, in context: ModelContext) {
        context.delete(workout)
        try? context.save()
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
