import XCTest
import SwiftData
@testable import FitnessApp

/// Штрихкод банки добавки: состав на дозу и сохранение в «Мои продукты» без дублей.
@MainActor
final class SupplementBarcodeTests: XCTestCase {
    private let whey = NutritionValues(kcal: 390, protein: 80, fat: 6, carbs: 7)

    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    func testGramsFromDose() {
        XCTAssertEqual(SupplementBarcode.grams(dose: "30", unit: "г"), 30)
        XCTAssertEqual(SupplementBarcode.grams(dose: "6–8", unit: "г"), 7)
        XCTAssertEqual(SupplementBarcode.grams(dose: "2,5", unit: "г"), 2.5)
        XCTAssertNil(SupplementBarcode.grams(dose: "1", unit: "порция"))
        XCTAssertNil(SupplementBarcode.grams(dose: "abc", unit: "г"))
        XCTAssertNil(SupplementBarcode.grams(dose: "0", unit: "г"))
    }

    func testCompositionForServing() {
        XCTAssertEqual(
            SupplementBarcode.compositionNote(whey, dose: "30", unit: "г"),
            "На 30 г: белок 24 г, углеводы 2,1 г, жиры 1,8 г, 117 ккал"
        )
        // Доза не в граммах — состав на 100 г.
        XCTAssertEqual(
            SupplementBarcode.compositionNote(whey, dose: "1", unit: "порция"),
            "На 100 г: белок 80 г, углеводы 7 г, жиры 6 г, 390 ккал"
        )
    }

    func testRescanReplacesOnlyCompositionLine() {
        let note = "После тренировки\nНа 30 г: белок 20 г, 100 ккал"
        XCTAssertEqual(
            SupplementBarcode.noteReplacingComposition(note, with: "На 30 г: белок 24 г, 117 ккал"),
            "После тренировки\nНа 30 г: белок 24 г, 117 ккал"
        )
        XCTAssertEqual(SupplementBarcode.noteReplacingComposition("", with: "На 30 г: белок 24 г, 117 ккал"),
                       "На 30 г: белок 24 г, 117 ккал")
    }

    func testSavedCanIsFoundLocallyAndNotDuplicated() throws {
        let context = try makeContext()
        let result = SupplementBarcode.Result(barcode: "4006381333931", name: "Whey Gold (ON)", per100g: whey, isLocal: false)

        let food = try XCTUnwrap(SupplementBarcode.saveAsFood(result, in: context))
        XCTAssertEqual(food.barcode, "4006381333931")
        XCTAssertEqual(food.proteinPer100g, 80)
        XCTAssertTrue(food.isCustom)

        let again = SupplementBarcode.saveAsFood(result, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Food>()), 1)
        XCTAssertTrue(again === food)

        let local = try XCTUnwrap(SupplementBarcode.local("4006381333931", in: context))
        XCTAssertTrue(local.isLocal)
        XCTAssertEqual(local.name, "Whey Gold (ON)")
        XCTAssertEqual(local.per100g, whey)
    }
}
