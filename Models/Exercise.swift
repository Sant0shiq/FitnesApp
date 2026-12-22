import Foundation
import SwiftData

/// Упражнение из справочника: «Жим штанги лёжа», «Бицепс» и т.д.
/// Это «что за упражнение», а не результат. Результаты хранятся в WorkoutExercise и WorkoutSet.
/// Название можно будет менять: прошлые тренировки хранят своё название отдельно.
@Model
final class Exercise {
    /// Постоянный ключ, например "bench_press". Не меняется при переименовании.
    /// По нему ищется прошлый результат и связывается программа A/B/C.
    var key: String = ""
    var name: String = ""
    var muscleGroup: String = ""
    /// Единица веса снаряда, обычно «кг».
    var unit: String = "кг"
    var note: String = ""
    /// Оборудование: «Штанга», «Гантели», «Тренажёр», «Свой вес»… Пусто — не указано. Появилось в схеме версии 2.
    var equipment: String = ""
    /// Где это упражнение выполнялось. При удалении упражнения из справочника
    /// у прошлых тренировок просто очищается ссылка, их данные остаются.
    @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise)
    var workoutExercises: [WorkoutExercise] = []

    init(key: String, name: String, muscleGroup: String, unit: String = "кг", note: String = "") {
        self.key = key
        self.name = name
        self.muscleGroup = muscleGroup
        self.unit = unit
        self.note = note
    }
}
