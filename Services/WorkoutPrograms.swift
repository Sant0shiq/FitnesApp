import Foundation

/// Упражнение из справочника по умолчанию.
struct ExerciseDefinition {
    let key: String
    let name: String
    let muscleGroup: String
    var unit: String = "кг"
}

/// Упражнение внутри программы: что делать и сколько.
struct ProgramExercise {
    let key: String
    let sets: Int
    let repMin: Int
    let repMax: Int
}

/// Программа тренировки A, B или C.
struct WorkoutProgram: Identifiable {
    let code: String
    let title: String
    let focus: String
    let exercises: [ProgramExercise]
    var id: String { code }
}

/// Программы A/B/C и справочник упражнений по умолчанию.
/// Программы описаны в коде, а названия упражнений хранятся в базе (Exercise),
/// поэтому их можно будет переименовать, не трогая программы.
enum WorkoutPrograms {
    static var catalog: [ExerciseDefinition] {
        [
            ExerciseDefinition(key: "bench_press", name: "Жим штанги лёжа", muscleGroup: "Грудь"),
            ExerciseDefinition(key: "lat_pulldown", name: "Вертикальная тяга", muscleGroup: "Спина"),
            ExerciseDefinition(key: "incline_db_press", name: "Наклонный жим гантелей", muscleGroup: "Грудь"),
            ExerciseDefinition(key: "horizontal_row", name: "Горизонтальная тяга", muscleGroup: "Спина"),
            ExerciseDefinition(key: "lateral_raise", name: "Разведения в стороны", muscleGroup: "Плечи"),
            ExerciseDefinition(key: "rear_delt", name: "Задняя дельта", muscleGroup: "Плечи"),
            ExerciseDefinition(key: "abs", name: "Пресс", muscleGroup: "Пресс"),
            ExerciseDefinition(key: "squat_or_leg_press", name: "Присед или жим ногами", muscleGroup: "Ноги"),
            ExerciseDefinition(key: "romanian_deadlift", name: "Румынская тяга", muscleGroup: "Ноги"),
            ExerciseDefinition(key: "leg_curl", name: "Сгибание ног", muscleGroup: "Ноги"),
            ExerciseDefinition(key: "leg_extension", name: "Разгибание ног", muscleGroup: "Ноги"),
            ExerciseDefinition(key: "calves", name: "Икры", muscleGroup: "Ноги"),
            ExerciseDefinition(key: "biceps", name: "Бицепс", muscleGroup: "Руки"),
            ExerciseDefinition(key: "triceps", name: "Трицепс", muscleGroup: "Руки"),
            ExerciseDefinition(key: "pullup_or_pulldown", name: "Вертикальная тяга / подтягивания", muscleGroup: "Спина"),
            ExerciseDefinition(key: "incline_press", name: "Наклонный жим", muscleGroup: "Грудь"),
            ExerciseDefinition(key: "chest_supported_row", name: "Тяга с упором грудью", muscleGroup: "Спина"),
            ExerciseDefinition(key: "seated_db_press", name: "Жим гантелей сидя", muscleGroup: "Плечи")
        ]
    }

    static var all: [WorkoutProgram] {
        [
            WorkoutProgram(code: "A", title: "Тренировка A", focus: "Грудь · спина · плечи", exercises: [
                ProgramExercise(key: "bench_press", sets: 4, repMin: 5, repMax: 8),
                ProgramExercise(key: "lat_pulldown", sets: 4, repMin: 8, repMax: 12),
                ProgramExercise(key: "incline_db_press", sets: 3, repMin: 8, repMax: 12),
                ProgramExercise(key: "horizontal_row", sets: 3, repMin: 8, repMax: 12),
                ProgramExercise(key: "lateral_raise", sets: 4, repMin: 12, repMax: 20),
                ProgramExercise(key: "rear_delt", sets: 3, repMin: 12, repMax: 20),
                ProgramExercise(key: "abs", sets: 3, repMin: 10, repMax: 20)
            ]),
            WorkoutProgram(code: "B", title: "Тренировка B", focus: "Ноги · руки", exercises: [
                ProgramExercise(key: "squat_or_leg_press", sets: 4, repMin: 6, repMax: 10),
                ProgramExercise(key: "romanian_deadlift", sets: 3, repMin: 6, repMax: 10),
                ProgramExercise(key: "leg_curl", sets: 3, repMin: 10, repMax: 15),
                ProgramExercise(key: "leg_extension", sets: 3, repMin: 10, repMax: 15),
                ProgramExercise(key: "calves", sets: 4, repMin: 10, repMax: 15),
                ProgramExercise(key: "biceps", sets: 3, repMin: 8, repMax: 12),
                ProgramExercise(key: "triceps", sets: 3, repMin: 8, repMax: 12)
            ]),
            WorkoutProgram(code: "C", title: "Тренировка C", focus: "Спина · грудь · плечи · руки", exercises: [
                ProgramExercise(key: "pullup_or_pulldown", sets: 4, repMin: 6, repMax: 10),
                ProgramExercise(key: "incline_press", sets: 4, repMin: 6, repMax: 10),
                ProgramExercise(key: "chest_supported_row", sets: 3, repMin: 8, repMax: 12),
                ProgramExercise(key: "seated_db_press", sets: 3, repMin: 8, repMax: 12),
                ProgramExercise(key: "lateral_raise", sets: 4, repMin: 12, repMax: 20),
                ProgramExercise(key: "biceps", sets: 3, repMin: 10, repMax: 12),
                ProgramExercise(key: "triceps", sets: 3, repMin: 10, repMax: 12),
                ProgramExercise(key: "abs", sets: 3, repMin: 10, repMax: 20)
            ])
        ]
    }

    static func program(code: String) -> WorkoutProgram? {
        all.first { $0.code == code }
    }

    /// Следующая программа по кругу: A → B → C → A. Без истории — A.
    static func nextCode(after code: String?) -> String {
        let codes = all.map(\.code)
        guard let code, let index = codes.firstIndex(of: code) else { return codes.first ?? "A" }
        return codes[(index + 1) % codes.count]
    }

    /// Название упражнения из справочника по умолчанию (для превью программы).
    static func defaultName(forKey key: String) -> String {
        catalog.first { $0.key == key }?.name ?? key
    }
}
