import XCTest
@testable import FitnessApp

/// Блок «Сила» на «Прогрессе»: выбор упражнений, рекорд и изменение за период.
final class StrengthProgressTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func item(_ key: String, daysAgo: Double, _ sets: [(Double, Int)], name: String? = nil) -> StrengthProgress.Item {
        StrengthProgress.Item(
            date: now.addingTimeInterval(-daysAgo * day),
            key: key,
            name: name ?? key,
            unit: "кг",
            sets: sets.map { (weight: $0.0, reps: $0.1) }
        )
    }

    func testMostFrequentFirstAndLimit() {
        var items: [StrengthProgress.Item] = []
        for i in 0..<6 { items.append(item("bench", daysAgo: Double(i), [(80, 8)])) }
        for i in 0..<3 { items.append(item("squat", daysAgo: Double(i), [(100, 5)])) }
        items.append(item("row", daysAgo: 1, [(60, 10)]))
        let rows = StrengthProgress.rows(items, since: now.addingTimeInterval(-30 * day), limit: 2)
        XCTAssertEqual(rows.map(\.key), ["bench", "squat"])
    }

    func testBodyweightExercisesSkipped() {
        let rows = StrengthProgress.rows([item("pullups", daysAgo: 1, [(0, 12)])], since: .distantPast)
        XCTAssertTrue(rows.isEmpty, "без веса график не нужен")
    }

    func testBestAndPeriodChange() throws {
        let items = [
            item("bench", daysAgo: 60, [(90, 3)]),
            item("bench", daysAgo: 20, [(80, 5)]),
            item("bench", daysAgo: 2, [(85, 5), (60, 12)], name: "Жим лёжа")
        ]
        let row = try XCTUnwrap(StrengthProgress.rows(items, since: now.addingTimeInterval(-30 * day)).first)
        XCTAssertEqual(row.name, "Жим лёжа", "название — из последней тренировки")
        XCTAssertEqual(row.best?.topWeight, 90)
        XCTAssertEqual(row.best?.topReps, 3)
        XCTAssertEqual(row.points.count, 3)
        XCTAssertEqual(row.periodPoints.count, 2, "тренировка 60 дней назад вне периода")
        // 80×5 → 93,3; 85×5 → 99,2: +6 %
        XCTAssertEqual(try XCTUnwrap(row.periodChangePercent), 6.25, accuracy: 0.01)
    }

    func testNoChangeWithOneSessionInPeriod() throws {
        let items = [item("bench", daysAgo: 40, [(80, 5)]), item("bench", daysAgo: 1, [(85, 5)])]
        let row = try XCTUnwrap(StrengthProgress.rows(items, since: now.addingTimeInterval(-7 * day)).first)
        XCTAssertNil(row.periodChangePercent)
    }

    func testHighRepsFallBackToWeight() {
        let point = StrengthPoint(date: now, estimatedMax: 0, topWeight: 40, topReps: 20)
        XCTAssertEqual(StrengthRow.value(point), 40)
    }

    func testChangeText() {
        XCTAssertEqual(StrengthProgress.changeText(6.25), "+6 %")
        XCTAssertEqual(StrengthProgress.changeText(-2.4), "−2 %")
        XCTAssertEqual(StrengthProgress.changeText(0.2), "0 %")
    }
}
