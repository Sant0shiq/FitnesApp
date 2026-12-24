import XCTest
import SwiftData
@testable import FitnessApp

/// Свой список добавок: выбор из справочника, своя добавка, подсказки под цель.
/// Ничего не удаляется: убрать из своих = выключить, история приёма остаётся.
@MainActor
final class SupplementCatalogTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        SupplementSeeder.seedIfNeeded(in: context)
        return context
    }

    private func supplement(_ key: String, in context: ModelContext) throws -> Supplement {
        try XCTUnwrap(try context.fetch(FetchDescriptor<Supplement>()).first { $0.key == key })
    }

    func testEverySeededSupplementHasExplicitCategory() {
        for item in SupplementSeeder.items {
            let category = SupplementCatalog.category(forKey: item.key)
            XCTAssertNotEqual(category, .custom, item.key)
        }
        // Нет ключа, попавшего в «Общее здоровье» только по умолчанию.
        let health: Set<String> = ["omega3", "omega_369", "fish_oil_high", "probiotic", "fiber", "coenzyme_q10",
                                   "green_tea", "nac", "ala", "curcumin", "lecithin", "spirulina", "chlorella", "tribulus"]
        for item in SupplementSeeder.items where SupplementCatalog.category(forKey: item.key) == .health {
            XCTAssertTrue(health.contains(item.key), "\(item.key) без явной группы")
        }
    }

    func testRecommendationKeysExistInCatalog() {
        let keys = Set(SupplementSeeder.items.map(\.key))
        for goal in [BodyGoal?.none] + BodyGoal.allCases.map(Optional.some) {
            let recs = SupplementCatalog.recommendations(for: goal)
            XCTAssertFalse(recs.isEmpty)
            XCTAssertEqual(Set(recs.map(\.key)).count, recs.count, "без повторов")
            for rec in recs {
                XCTAssertTrue(keys.contains(rec.key), rec.key)
                XCTAssertFalse(rec.reason.isEmpty)
            }
        }
    }

    func testSuggestionsSkipSupplementsAlreadyMine() throws {
        let context = try makeContext()
        let all = try context.fetch(FetchDescriptor<Supplement>())
        // Креатин и протеин включены по умолчанию — их не советуем.
        let lose = SupplementCatalog.suggestions(for: .lose, supplements: all).map(\.id)
        XCTAssertFalse(lose.contains("creatine"))
        XCTAssertFalse(lose.contains("protein"))
        XCTAssertEqual(lose.first, "fiber")

        let limited = SupplementCatalog.suggestions(for: .gain, supplements: all, limit: 2)
        XCTAssertEqual(limited.map(\.id), ["gainer", "casein"])
    }

    func testAddingFromCatalogAndRemovingKeepsHistory() throws {
        let context = try makeContext()
        let fiber = try supplement("fiber", in: context)
        XCTAssertFalse(fiber.isActive)

        XCTAssertTrue(SupplementService.setActive(fiber, true, in: context))
        XCTAssertTrue(SupplementService.markTaken(fiber, in: context))

        XCTAssertTrue(SupplementService.setActive(fiber, false, in: context))
        XCTAssertFalse(try supplement("fiber", in: context).isActive)
        let intakes = try context.fetch(FetchDescriptor<SupplementIntake>())
        XCTAssertEqual(intakes.map(\.supplementKey), ["fiber"], "история приёма осталась")

        // Убранная добавка не попадает в «Сегодня».
        let today = SupplementsTodayViewModel(supplements: try context.fetch(FetchDescriptor<Supplement>()), intakesToday: intakes)
        XCTAssertFalse(today.rows.contains { $0.supplement.key == "fiber" })
    }

    func testCustomSupplementIsAddedToMineAtTheEnd() throws {
        let context = try makeContext()
        let maxPosition = try context.fetch(FetchDescriptor<Supplement>()).map(\.position).max() ?? 0

        let custom = try XCTUnwrap(SupplementService.addCustom(
            name: "  Омега-3 Now  ", dose: " 2 ", unit: "капс.", isDaily: true, in: context
        ))
        XCTAssertTrue(SupplementCatalog.isCustom(custom.key))
        XCTAssertEqual(SupplementCatalog.category(forKey: custom.key), .custom)
        XCTAssertEqual(custom.name, "Омега-3 Now")
        XCTAssertEqual(custom.dose, "2")
        XCTAssertTrue(custom.isActive)
        XCTAssertEqual(custom.position, maxPosition + 1)

        // Повторный запуск справочника не трогает свою добавку и не плодит дубли.
        let count = try context.fetchCount(FetchDescriptor<Supplement>())
        SupplementSeeder.seedIfNeeded(in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Supplement>()), count)
        XCTAssertTrue(SupplementService.markTaken(custom, in: context))
    }

    func testCustomSupplementNeedsNameAndDose() throws {
        let context = try makeContext()
        let before = try context.fetchCount(FetchDescriptor<Supplement>())
        XCTAssertNil(SupplementService.addCustom(name: " ", dose: "1", unit: "г", isDaily: false, in: context))
        XCTAssertNil(SupplementService.addCustom(name: "Что-то", dose: "", unit: "г", isDaily: false, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Supplement>()), before)
    }

    func testTwoCustomSupplementsGetDifferentKeys() throws {
        let context = try makeContext()
        let a = try XCTUnwrap(SupplementService.addCustom(name: "A", dose: "1", unit: "г", isDaily: false, in: context))
        let b = try XCTUnwrap(SupplementService.addCustom(name: "A", dose: "1", unit: "г", isDaily: false, in: context))
        XCTAssertNotEqual(a.key, b.key)
    }
}
