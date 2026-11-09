import Foundation
import SwiftData

/// Конкретное упражнение в конкретной тренировке: цель (4 × 5–8) и выполненные подходы.
/// Название, группа мышц и единица копируются сюда в момент начала тренировки,
/// поэтому прошлые тренировки не меняются, если упражнение потом переименовать или удалить.
@Model
final class WorkoutExercise {
    /// Порядок в тренировке (0, 1, 2…).
    var position: Int = 0
    var targetSets: Int = 3
    var repMin: Int = 8
    var repMax: Int = 12

    /// Сохранённые данные упражнения на момент тренировки.
    var exerciseKey: String = ""
    var exerciseName: String = ""
    var muscleGroup: String = ""
    var unit: String = "кг"

    /// Ссылка на упражнение в справочнике. Может стать nil, если упражнение удалят.
    var exercise: Exercise?
    var workout: Workout?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workoutExercise)
    var sets: [WorkoutSet] = []

    /// Копирует данные упражнения. Связи (exercise, workout) назначаются после
    /// добавления в базу — так надёжнее в SwiftData на iOS 17.
    init(snapshotOf exercise: Exercise, position: Int, targetSets: Int, repMin: Int, repMax: Int) {
        self.position = position
        self.targetSets = targetSets
        self.repMin = repMin
        self.repMax = repMax
        self.exerciseKey = exercise.key
        self.exerciseName = exercise.name
        self.muscleGroup = exercise.muscleGroup
        self.unit = exercise.unit
    }

    /// Подходы по порядку номеров. Удалённые, но ещё не сохранённые подходы не показываются:
    /// на iOS 17 они какое-то время остаются в связи `sets`.
    var orderedSets: [WorkoutSet] {
        sets.filter { !$0.isDeleted }.sorted { $0.setNumber < $1.setNumber }
    }

    /// Выполненные подходы.
    var completedSets: [WorkoutSet] {
        orderedSets.filter { $0.isCompleted }
    }

    /// «4 × 5–8»
    var targetText: String {
        repMin == repMax
            ? "\(targetSets) × \(repMax)"
            : "\(targetSets) × \(repMin)–\(repMax)"
    }
}
