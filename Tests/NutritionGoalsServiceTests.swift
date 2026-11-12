import XCTest
import SwiftData
@testable import FitnessApp

/// Цели питания: границы, расчёт калорий по БЖУ, сохранение в настройках.
@MainActor
final class NutritionGoalsServiceTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    func testDefaultsMatchStartingGoals() {
        let defaults = NutritionGoalsService.defaults
        XCTAssertEqual(defaults, NutritionGoals(calories: 2750, protein: 200, fat: 80, carbs: 290))
        XCTAssertEqual(NutritionGoalsService.current(from: nil), defaults)
    }

    func testCaloriesFromMacrosAndGap() {
        let goals = NutritionGoals(calories: 2750, protein: 200, fat: 80, carbs: 290)
        // 200·4 + 80·9 + 290·4 = 2680
        XCTAssertEqual(goals.caloriesFromMacros, 2680)
        XCTAssertEqual(goals.calorieGap, 70)
        XCTAssertNil(NutritionGoalsService.gapNote(for: goals))
    }

    func testGapNoteAppearsOnlyForNoticeableDifference() {
        let over = NutritionGoals(calories: 3000, protein: 200, fat: 80, carbs: 290)
        let under = NutritionGoals(calories: 2500, protein: 200, fat: 80, carbs: 290)
        XCTAssertEqual(NutritionGoalsService.gapNote(for: over)?.contains("на 320 ккал больше"), true)
        XCTAssertEqual(NutritionGoalsService.gapNote(for: under)?.contains("на 180 ккал меньше"), true)
    }

    func testMatchingCaloriesRoundsToStepAndStaysInRange() {
        let goals = NutritionGoals(calories: 2750, protein: 200, fat: 80, carbs: 290)
        XCTAssertEqual(NutritionGoalsService.matchingCalories(for: goals), 2700)

        let tiny = NutritionGoals(calories: 2000, protein: 10, fat: 5, carbs: 10)
        XCTAssertEqual(NutritionGoalsService.matchingCalories(for: tiny), NutritionGoalsService.calorieRange.lowerBound)
    }

    func testClampKeepsValuesInsideRanges() {
        let clamped = NutritionGoalsService.clamped(NutritionGoals(calories: 300, protein: -5, fat: 999, carbs: 5000))
        XCTAssertEqual(clamped, NutritionGoals(calories: 1000, protein: 0, fat: 300, carbs: 800))
    }

    func testSaveWritesGoalsAndKeepsSingleSettingsRecord() throws {
        let context = try makeContext()
        let goals = NutritionGoals(calories: 2400, protein: 180, fat: 70, carbs: 260)

        XCTAssertTrue(NutritionGoalsService.save(goals, in: context))
        XCTAssertTrue(NutritionGoalsService.save(goals, in: context))

        let stored = try context.fetch(FetchDescriptor<UserSettings>())
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(NutritionGoalsService.current(from: stored.first), goals)
        XCTAssertFalse(context.hasChanges)
    }

    func testSaveDoesNotTouchOtherSettingsOrDiary() throws {
        let context = try makeContext()
        XCTAssertTrue(WaterService.setGoal(3500, in: context))
        let entry = MealEntry(
            mealType: .lunch,
            name: "Плов",
            grams: 300,
            nutrition: NutritionValues(kcal: 540, protein: 18, fat: 21, carbs: 69)
        )
        context.insert(entry)
        try context.save()

        XCTAssertTrue(NutritionGoalsService.save(NutritionGoals(calories: 2000, protein: 150, fat: 60, carbs: 215), in: context))

        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertEqual(settings.waterGoalMl, 3500)
        XCTAssertEqual(settings.calorieGoal, 2000)
        let entries = try context.fetch(FetchDescriptor<MealEntry>())
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.kcal ?? 0, 540, accuracy: 0.001)
    }

    func testSaveClampsOutOfRangeValues() throws {
        let context = try makeContext()
        XCTAssertTrue(NutritionGoalsService.save(NutritionGoals(calories: 100, protein: 1000, fat: 80, carbs: 290), in: context))

        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertEqual(settings.calorieGoal, 1000)
        XCTAssertEqual(settings.proteinGoal, 400)
    }
}
