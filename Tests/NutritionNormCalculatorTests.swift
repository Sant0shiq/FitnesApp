import XCTest
import SwiftData
@testable import FitnessApp

/// Расчёт нормы КБЖУ по анкете (Миффлин — Сан Жеор) и сохранение ответов.
@MainActor
final class NutritionNormCalculatorTests: XCTestCase {
    private let man = BodyProfile(sex: .male, age: 31, heightCm: 190, weightKg: 110, activity: .moderate, goal: .lose)
    private let woman = BodyProfile(sex: .female, age: 25, heightCm: 165, weightKg: 60, activity: .light, goal: .maintain)

    func testBmrMifflinStJeor() {
        // 10·110 + 6,25·190 − 5·31 + 5 = 2137,5
        XCTAssertEqual(NutritionNormCalculator.bmr(man), 2137.5, accuracy: 0.01)
        // 10·60 + 6,25·165 − 5·25 − 161 = 1345,25
        XCTAssertEqual(NutritionNormCalculator.bmr(woman), 1345.25, accuracy: 0.01)
    }

    func testLoseGoalForMan() {
        let norm = NutritionNormCalculator.norm(for: man)
        XCTAssertEqual(norm.bmr, 2138)
        XCTAssertEqual(norm.maintenance, 3313)
        // 3313 · 0,85 ≈ 2816 → 2800; белок 2 г/кг = 220; жиры ≤ 30 % = 93 → 95; углеводы — остаток 270.
        XCTAssertEqual(norm.goals, NutritionGoals(calories: 2800, protein: 220, fat: 95, carbs: 270))
    }

    func testMaintainGoalForWoman() {
        let norm = NutritionNormCalculator.norm(for: woman)
        XCTAssertEqual(norm.goals, NutritionGoals(calories: 1850, protein: 95, fat: 55, carbs: 245))
    }

    func testGainAddsCaloriesAndCaloriesNeverBelowBmr() {
        var gain = woman
        gain.goal = .gain
        XCTAssertGreaterThan(NutritionNormCalculator.norm(for: gain).goals.calories,
                             NutritionNormCalculator.norm(for: woman).goals.calories)
        for activity in ActivityLevel.allCases {
            var p = woman
            p.activity = activity
            p.goal = .lose
            let norm = NutritionNormCalculator.norm(for: p)
            XCTAssertGreaterThanOrEqual(norm.goals.calories + NutritionGoalsService.calorieStep / 2, norm.bmr)
        }
    }

    func testValidation() {
        XCTAssertTrue(NutritionNormCalculator.isValid(man))
        var bad = man
        bad.age = 10
        XCTAssertFalse(NutritionNormCalculator.isValid(bad))
        bad = man
        bad.weightKg = 400
        XCTAssertFalse(NutritionNormCalculator.isValid(bad))
    }

    func testApplySavesAnswersAndGoalsOnly() throws {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        context.insert(WeightEntry(weight: 110))
        try context.save()
        XCTAssertNil(NutritionNormCalculator.savedProfile(SettingsService.ensureSettings(in: context), weightKg: 110))

        let norm = NutritionNormCalculator.norm(for: man)
        XCTAssertTrue(NutritionNormCalculator.apply(man, norm: norm, in: context))

        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertEqual(settings.goalRaw, "lose")
        XCTAssertEqual(settings.calorieGoal, 2800)
        XCTAssertEqual(settings.proteinGoal, 220)
        XCTAssertEqual(NutritionNormCalculator.savedProfile(settings, weightKg: 110), man)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WeightEntry>()).count, 1, "история веса не меняется")
    }
}
