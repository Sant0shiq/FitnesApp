import Foundation
import SwiftData

/// Своя программа тренировок (появилась в схеме версии 2).
/// Программы A/B/C остаются в коде как готовые шаблоны; своя программа хранится в базе.
/// Тренировка по своей программе пишет её `code` в `Workout.templateCode`,
/// поэтому история тренировок не зависит от того, переименуют или удалят программу.
@Model
final class WorkoutPlan {
    /// Постоянный код программы, например "P-3F2A…". Не меняется при переименовании.
    var code: String = ""
    var title: String = ""
    /// Короткое описание: «Спина · бицепс».
    var focus: String = ""
    /// Порядок в списке программ.
    var position: Int = 0
    var createdAt: Date = Date.now
    /// Скрытая программа не показывается в списке, но её тренировки остаются.
    var isArchived: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \WorkoutPlanExercise.plan)
    var exercises: [WorkoutPlanExercise] = []

    init(code: String = "P-" + UUID().uuidString, title: String, focus: String = "", position: Int = 0) {
        self.code = code
        self.title = title
        self.focus = focus
        self.position = position
    }

    /// Упражнения в порядке программы.
    var orderedExercises: [WorkoutPlanExercise] {
        exercises.filter { !$0.isDeleted }.sorted { $0.position < $1.position }
    }
}

/// Упражнение внутри своей программы: ключ упражнения из справочника и цель подходов.
@Model
final class WorkoutPlanExercise {
    var position: Int = 0
    /// Ключ `Exercise.key`. Ссылка по ключу, а не связью: удаление упражнения не ломает программу.
    var exerciseKey: String = ""
    var sets: Int = 3
    var repMin: Int = 8
    var repMax: Int = 12
    /// Отдых между подходами в секундах; nil — по умолчанию.
    var restSeconds: Int? = nil
    var plan: WorkoutPlan?

    init(exerciseKey: String, position: Int, sets: Int = 3, repMin: Int = 8, repMax: Int = 12, restSeconds: Int? = nil) {
        self.exerciseKey = exerciseKey
        self.position = position
        self.sets = sets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
    }
}
