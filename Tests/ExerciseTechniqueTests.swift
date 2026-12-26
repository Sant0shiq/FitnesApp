import XCTest
import UIKit
@testable import FitnessApp

/// Техника упражнений: у каждого упражнения справочника есть рисунки, схема мышц и подсказки.
final class ExerciseTechniqueTests: XCTestCase {
    func testEveryCatalogExerciseHasTechnique() {
        for definition in WorkoutPrograms.catalog {
            let technique = ExerciseTechnique.catalog[definition.key]
            XCTAssertNotNil(technique, definition.key)
            XCTAssertFalse(technique?.primaryMuscles.isEmpty ?? true, definition.key)
            XCTAssertFalse(technique?.cues.isEmpty ?? true, definition.key)
        }
    }

    func testEveryTechniqueImageIsBundled() {
        for definition in WorkoutPrograms.catalog {
            guard let content = TechniqueGuide.content(key: definition.key, name: definition.name, muscleGroup: definition.muscleGroup) else {
                XCTFail(definition.key); continue
            }
            for name in content.frameNames {
                XCTAssertNotNil(UIImage(named: name), name)
            }
            XCTAssertNotNil(UIImage(named: content.muscleImageName), content.muscleImageName)
        }
        for (hero, keys) in ExerciseTechnique.heroFrames {
            for key in keys.keys {
                for name in TechniqueGuide.frameNames(key: key, heroID: hero) {
                    XCTAssertNotNil(UIImage(named: name), name)
                }
            }
        }
        for group in ExerciseTechnique.groups.values {
            XCTAssertNotNil(UIImage(named: group.imageName), group.imageName)
        }
    }

    func testCustomExerciseGetsGroupMuscleMapWithoutFrames() {
        let content = TechniqueGuide.content(key: "custom_123", name: "Моё упражнение", muscleGroup: "Грудь")
        XCTAssertNotNil(content)
        XCTAssertEqual(content?.hasFrames, false)
        XCTAssertEqual(content?.muscleImageName, "muscles_group_chest")
        XCTAssertEqual(content?.title, "Моё упражнение")
    }

    func testEveryPickerGroupExceptOtherHasMuscleMap() {
        for group in WorkoutService.muscleGroups where group != "Другое" {
            XCTAssertNotNil(ExerciseTechnique.groups[group], group)
        }
        XCTAssertNil(TechniqueGuide.content(key: "custom_1", name: "X", muscleGroup: "Другое"))
    }

    func testHeroFramesPreferOwnHeroThenFallBack() throws {
        let (hero, frames) = try XCTUnwrap(ExerciseTechnique.heroFrames.first { !$0.value.isEmpty })
        let (key, count) = try XCTUnwrap(frames.first)
        XCTAssertGreaterThanOrEqual(count, 2)
        XCTAssertEqual(TechniqueGuide.frameNames(key: key, heroID: hero), (1...count).map { "hero_\(hero)_\(key)_\($0)" })
        // Герой без своих кадров получает кадры другого героя, а не пустой экран.
        let other = HeroAvatars.all.map(\.id).first { ExerciseTechnique.heroFrames[$0]?[key] == nil }
        if let other {
            XCTAssertFalse(TechniqueGuide.frameNames(key: key, heroID: other).isEmpty)
        }
        XCTAssertEqual(TechniqueGuide.frameNames(key: "custom_1", heroID: hero), [])
    }

    func testFrameLoopGoesThereAndBack() {
        let content = TechniqueContent(title: "X", frameNames: ["a", "b", "c"], muscleImageName: "m",
                                       primaryMuscles: [], secondaryMuscles: [], cues: [])
        XCTAssertEqual(content.loop, ["a", "b", "c", "b"])
        let two = TechniqueContent(title: "X", frameNames: ["a", "b"], muscleImageName: "m",
                                   primaryMuscles: [], secondaryMuscles: [], cues: [])
        XCTAssertEqual(two.loop, ["a", "b"])
    }
}
