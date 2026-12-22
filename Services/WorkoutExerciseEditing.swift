import Foundation
import SwiftData

/// Почему упражнение нельзя создать, добавить или заменить. Текст показывается пользователю.
enum WorkoutEditError: LocalizedError, Equatable {
    case emptyName
    case duplicateName(String)
    case alreadyInWorkout(String)
    case hasEnteredSets
    case workoutFinished

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Введите название упражнения."
        case .duplicateName(let name):
            return "Упражнение «\(name)» уже есть в справочнике."
        case .alreadyInWorkout(let name):
            return "«\(name)» уже есть в этой тренировке."
        case .hasEnteredSets:
            return "В упражнении уже записаны подходы. Удалите их или добавьте новое упражнение в конец тренировки."
        case .workoutFinished:
            return "Завершённую тренировку так изменить нельзя."
        }
    }
}

/// Свои упражнения, добавление и замена упражнения в идущей тренировке.
/// Схема данных не меняется: используются существующие `Exercise` и `WorkoutExercise`.
extension WorkoutService {
    /// Группы мышц для своих упражнений (те же, что у встроенных, плюс «Другое»).
    static let muscleGroups = ["Грудь", "Спина", "Ноги", "Плечи", "Руки", "Пресс", "Другое"]

    /// С этого начинается ключ упражнения, созданного пользователем.
    static let customKeyPrefix = "custom_"

    /// Создаёт своё упражнение в справочнике. Название не может быть пустым
    /// и не должно совпадать с существующим (без учёта регистра).
    @discardableResult
    static func createExercise(
        name: String,
        muscleGroup: String,
        unit: String = "кг",
        in context: ModelContext
    ) throws -> Exercise {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw WorkoutEditError.emptyName }

        let existing = try context.fetch(FetchDescriptor<Exercise>())
        if let same = existing.first(where: { $0.name.compare(trimmed, options: .caseInsensitive) == .orderedSame }) {
            throw WorkoutEditError.duplicateName(same.name)
        }

        return try commit(context, action: "create exercise") {
            let exercise = Exercise(
                key: customKeyPrefix + UUID().uuidString.lowercased(),
                name: trimmed,
                muscleGroup: muscleGroup,
                unit: unit
            )
            context.insert(exercise)
            return exercise
        }
    }

    /// Добавляет упражнение в конец идущей тренировки с пустыми подходами.
    @discardableResult
    static func addExercise(
        _ exercise: Exercise,
        to workout: Workout,
        targetSets: Int = 3,
        repMin: Int = 8,
        repMax: Int = 12,
        in context: ModelContext
    ) throws -> WorkoutExercise {
        guard !workout.isFinished else { throw WorkoutEditError.workoutFinished }
        guard !contains(workout, key: exercise.key) else {
            throw WorkoutEditError.alreadyInWorkout(exercise.name)
        }

        return try commit(context, action: "add exercise") {
            let lastPosition = liveExercises(of: workout).map(\.position).max() ?? -1
            let item = WorkoutExercise(
                snapshotOf: exercise,
                position: lastPosition + 1,
                targetSets: targetSets,
                repMin: repMin,
                repMax: repMax
            )
            context.insert(item)
            item.exercise = exercise
            item.workout = workout

            for number in 1...max(targetSets, 1) {
                let set = WorkoutSet(setNumber: number)
                context.insert(set)
                set.workoutExercise = item
            }
            return item
        }
    }

    /// Заменяет упражнение в идущей тренировке на другое, сохраняя место и цель (подходы × повторения).
    /// Разрешено, только пока в упражнении ничего не записано: так чужие результаты
    /// не попадут в историю другого упражнения. Постоянный план A/B/C не меняется.
    static func replaceExercise(
        _ item: WorkoutExercise,
        with exercise: Exercise,
        in context: ModelContext
    ) throws {
        guard let workout = item.workout, !workout.isFinished else { throw WorkoutEditError.workoutFinished }
        guard item.exerciseKey != exercise.key else { return }
        guard !contains(workout, key: exercise.key) else {
            throw WorkoutEditError.alreadyInWorkout(exercise.name)
        }
        // Сначала сохраняем то, что введено в полях: проверка ниже должна видеть актуальные подходы.
        try save(context, reason: "pending edits before replace exercise")
        guard !hasEnteredSets(item) else { throw WorkoutEditError.hasEnteredSets }

        try commit(context, action: "replace exercise") {
            item.exerciseKey = exercise.key
            item.exerciseName = exercise.name
            item.muscleGroup = exercise.muscleGroup
            item.unit = exercise.unit
            item.exercise = exercise
        }
    }

    /// Есть ли в упражнении хоть один подход с весом, повторениями или отметкой «выполнен».
    static func hasEnteredSets(_ item: WorkoutExercise) -> Bool {
        item.orderedSets.contains { $0.isCompleted || $0.reps > 0 || $0.weight > 0 }
    }

    private static func liveExercises(of workout: Workout) -> [WorkoutExercise] {
        workout.workoutExercises.filter { !$0.isDeleted }
    }

    private static func contains(_ workout: Workout, key: String) -> Bool {
        liveExercises(of: workout).contains { $0.exerciseKey == key }
    }
}
