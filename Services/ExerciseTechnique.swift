import Foundation

/// Как выполнять упражнение: кадры движения, мышцы и короткие подсказки.
/// Данные лежат в ExerciseTechniqueCatalog.swift (генерируется из tools/technique/catalog.json).
/// Ничего не хранится в базе: схема SwiftData не меняется.
struct ExerciseTechnique: Equatable {
    /// Сколько кадров движения: картинки tech_<key>_1 … tech_<key>_N в Assets/Technique.
    let frameCount: Int
    /// Мышцы, которые работают больше всего (на схеме красные).
    let primaryMuscles: [String]
    /// Мышцы-помощники (на схеме оранжевые).
    let secondaryMuscles: [String]
    let cues: [String]
}

/// Схема мышц для группы: показывается у своих упражнений, для которых нет рисунков.
struct MuscleGroupMap: Equatable {
    let imageName: String
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
}

/// Что показать на экране «Техника выполнения».
struct TechniqueContent: Equatable {
    let title: String
    /// Пусто — рисунков движения нет (своё упражнение), есть только схема мышц.
    let frameNames: [String]
    let muscleImageName: String
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
    let cues: [String]

    var hasFrames: Bool { !frameNames.isEmpty }

    /// Порядок кадров «туда и обратно»: 1-2-3-2-1-… Для двух кадров просто 1-2-1-2.
    var loop: [String] {
        guard frameNames.count > 2 else { return frameNames }
        return frameNames + frameNames.dropFirst().dropLast().reversed()
    }
}

enum TechniqueGuide {
    /// Техника для упражнения: сначала по ключу из справочника, иначе схема мышц по группе.
    /// nil — показать нечего (группа «Другое» или неизвестная).
    static func content(key: String, name: String, muscleGroup: String) -> TechniqueContent? {
        if let technique = ExerciseTechnique.catalog[key] {
            return TechniqueContent(
                title: name,
                frameNames: (1...max(technique.frameCount, 1)).map { "tech_\(key)_\($0)" },
                muscleImageName: "muscles_\(key)",
                primaryMuscles: technique.primaryMuscles,
                secondaryMuscles: technique.secondaryMuscles,
                cues: technique.cues
            )
        }
        if let group = ExerciseTechnique.groups[muscleGroup] {
            return TechniqueContent(
                title: name,
                frameNames: [],
                muscleImageName: group.imageName,
                primaryMuscles: group.primaryMuscles,
                secondaryMuscles: group.secondaryMuscles,
                cues: []
            )
        }
        return nil
    }

    /// Авторы рисунков. Лицензия CC BY-SA 4.0 требует указывать их рядом с рисунками и в «Источниках».
    static let drawingsCredit = "Рисунки: Bryl Lim, Workout Guide, на основе Everkinetic. Лицензия CC BY-SA 4.0."
    static let bodyMapCredit = "Схема мышц: react-native-body-highlighter, ELABBASSI Hicham. Лицензия MIT."
}
