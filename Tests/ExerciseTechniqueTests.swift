import XCTest
import UIKit
@testable import FitnessApp

/// Техника упражнений: у каждого упражнения справочника есть рисунки, схема мышц и подсказки.
final class ExerciseTechniqueTests: XCTestCase {
    func testEveryCatalogExerciseHasTechnique() {
        for definition in WorkoutPrograms.catalog {
            let technique = ExerciseTechnique.catalog[definition.key]
            XCTAssertNotNil(technique, definition.key)
            XCTAssertGreaterThanOrEqual(technique?.frameCount ?? 0, 2, definition.key)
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

    func testFrameLoopGoesThereAndBack() {
        let three = TechniqueGuide.content(key: "squat_or_leg_press", name: "Присед", muscleGroup: "Ноги")
        XCTAssertEqual(three?.loop, ["tech_squat_or_leg_press_1", "tech_squat_or_leg_press_2", "tech_squat_or_leg_press_3", "tech_squat_or_leg_press_2"])
        let two = TechniqueGuide.content(key: "bench_press", name: "Жим", muscleGroup: "Грудь")
        XCTAssertEqual(two?.loop, ["tech_bench_press_1", "tech_bench_press_2"])
    }
}
