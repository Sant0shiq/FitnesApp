import Foundation

/// Как выполнять упражнение: кадры движения (показывает герой пользователя), мышцы и короткие подсказки.
/// Данные лежат в ExerciseTechniqueCatalog.swift (генерируется из tools/technique/catalog.json).
/// Ничего не хранится в базе: схема SwiftData не меняется.
struct ExerciseTechnique: Equatable {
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
    /// Пусто — кадров движения нет (своё упражнение или герой ещё не нарисован), есть схема мышц.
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
    /// Кадры показывает выбранный герой; если его кадры ещё не готовы — другой герой, у которого они есть.
    /// nil — показать нечего (группа «Другое» или неизвестная).
    static func content(key: String, name: String, muscleGroup: String,
                        heroID: String = HeroAvatars.load()?.heroID ?? HeroAvatars.all[0].id) -> TechniqueContent? {
        if let technique = ExerciseTechnique.catalog[key] {
            return TechniqueContent(
                title: name,
                frameNames: frameNames(key: key, heroID: heroID),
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

    /// Кадры героя: hero_<id>_<key>_1…N. Свой герой в приоритете, затем остальные по порядку.
    static func frameNames(key: String, heroID: String) -> [String] {
        let order = [heroID] + HeroAvatars.all.map(\.id).filter { $0 != heroID }
        guard let hero = order.first(where: { (ExerciseTechnique.heroFrames[$0]?[key] ?? 0) > 0 }),
              let count = ExerciseTechnique.heroFrames[hero]?[key] else { return [] }
        return (1...count).map { "hero_\(hero)_\(key)_\($0)" }
    }

    static let bodyMapCredit = "Схема мышц: react-native-body-highlighter, ELABBASSI Hicham. Лицензия MIT."
}
