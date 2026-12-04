import XCTest
import SwiftData
@testable import FitnessApp

/// Еда по фото: подбор вариантов из базы по меткам Vision. Сам Vision здесь не вызывается:
/// на симуляторе CI его модель может быть недоступна, а логика подбора от неё не зависит.
@MainActor
final class FoodPhotoRecognizerTests: XCTestCase {
    private func makeFoods() throws -> (ModelContext, [Food]) {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        FoodSeeder.seedIfNeeded(in: context)
        return (context, try context.fetch(FetchDescriptor<Food>(sortBy: [SortDescriptor(\Food.name)])))
    }

    private func names(_ labels: [PhotoLabel], _ foods: [Food]) -> [String] {
        FoodPhotoRecognizer.candidates(for: labels, in: foods).map(\.name)
    }

    func testChocolateBarSuggestsSnickersFirst() throws {
        let (_, foods) = try makeFoods()
        let result = names([PhotoLabel(identifier: "chocolate", confidence: 0.7)], foods)
        XCTAssertEqual(result.first, "Сникерс (батончик)")
        XCTAssertTrue(result.contains("Марс (батончик)"))
    }

    func testMoreConfidentLabelWins() throws {
        let (_, foods) = try makeFoods()
        let result = names([
            PhotoLabel(identifier: "soup", confidence: 0.2),
            PhotoLabel(identifier: "rice", confidence: 0.8)
        ], foods)
        XCTAssertTrue(result.first?.hasPrefix("Плов") == true, "\(result)")
        XCTAssertTrue(result.contains("Плов узбекский (примерно)"))
        XCTAssertTrue(result.contains { $0.hasPrefix("Шурпа") })
    }

    func testMultiWordAndPluralLabelsAreMatchedByWords() {
        XCTAssertTrue(FoodPhotoRecognizer.terms(for: "french_fries").contains("Картофель фри"))
        XCTAssertTrue(FoodPhotoRecognizer.terms(for: "dumplings").contains("Манты"))
        XCTAssertTrue(FoodPhotoRecognizer.terms(for: "Ice_Cream").contains("Мороженое"))
        XCTAssertEqual(FoodPhotoRecognizer.terms(for: "sofa"), [])
    }

    func testLowConfidenceAndUnknownLabelsGiveNothing() throws {
        let (_, foods) = try makeFoods()
        XCTAssertTrue(names([PhotoLabel(identifier: "pizza", confidence: 0.01)], foods).isEmpty)
        XCTAssertTrue(names([PhotoLabel(identifier: "people", confidence: 0.9)], foods).isEmpty)
    }

    func testNoDuplicatesAndAtMostMaxCandidates() throws {
        let (_, foods) = try makeFoods()
        let result = names([
            PhotoLabel(identifier: "food", confidence: 0.9),
            PhotoLabel(identifier: "fruit", confidence: 0.6),
            PhotoLabel(identifier: "apple", confidence: 0.5),
            PhotoLabel(identifier: "vegetable", confidence: 0.4),
            PhotoLabel(identifier: "nut", confidence: 0.3),
            PhotoLabel(identifier: "candy", confidence: 0.3)
        ], foods)
        XCTAssertEqual(result.count, Set(result).count)
        XCTAssertLessThanOrEqual(result.count, FoodPhotoRecognizer.maxCandidates)
        XCTAssertEqual(result.first, "Яблоко")
    }

    /// Каждое слово поиска должно находить хотя бы один продукт встроенной базы —
    /// иначе метка Vision ничего не предложит.
    func testEverySearchTermFindsAFood() throws {
        let (_, foods) = try makeFoods()
        let terms = Set(FoodPhotoRecognizer.searchTerms.values.flatMap { $0 })
        let missing = terms.filter { term in !foods.contains { $0.name.localizedCaseInsensitiveContains(term) } }
        XCTAssertTrue(missing.isEmpty, "Не находят продукт: \(missing.sorted())")
    }

    func testCandidatesDoNotChangeData() throws {
        let (context, foods) = try makeFoods()
        _ = names([PhotoLabel(identifier: "pizza", confidence: 0.9)], foods)
        XCTAssertFalse(context.hasChanges)
    }
}
