import Foundation

/// Быстрый ввод текущего подхода: шаг веса и «как в прошлый раз».
/// Схема данных не меняется: правятся поля существующего `WorkoutSet`.
extension WorkoutService {
    /// Шаг изменения веса кнопками «−» и «+», кг.
    static let weightStep: Double = 2.5

    /// Текущий подход упражнения — первый невыполненный. nil, если тренировка завершена или все подходы выполнены.
    static func currentSet(of item: WorkoutExercise) -> WorkoutSet? {
        if item.workout?.isFinished == true { return nil }
        return item.orderedSets.first { !$0.isCompleted }
    }

    /// Новый вес после нажатия шага. Вес никогда не уходит ниже нуля.
    /// Если поле пустое, а есть вес прошлого раза: «+» сначала подставляет его как есть,
    /// «−» отсчитывает шаг от него.
    static func steppedWeight(current: Double, fallback: Double?, step: Double) -> Double {
        if current > 0 {
            return max(current + step, 0)
        }
        let base = fallback ?? 0
        if base > 0 && step > 0 {
            return base
        }
        return max(base + step, 0)
    }

    /// Меняет вес подхода на шаг. Без сохранения: как ввод в поле, сохранится при следующем действии.
    static func adjustWeight(of set: WorkoutSet, by step: Double, fallback: Double?) {
        set.weight = steppedWeight(current: set.weight, fallback: fallback, step: step)
    }

    /// Подставляет вес и повторы из прошлого раза. RIR и отметку выполнения не трогает.
    static func fill(_ set: WorkoutSet, from snapshot: SetSnapshot) {
        set.weight = snapshot.weight
        set.reps = snapshot.reps
    }
}
