import XCTest
@testable import FitnessApp

/// PDF-отчёт: содержимое разделов, питание по дням, имя файла и сам PDF.
final class ProgressReportTests: XCTestCase {
    private let calendar = Calendar.current

    private func day(_ offset: Int, hour: Int = 12) -> Date {
        let today = calendar.startOfDay(for: .now)
        let date = calendar.date(byAdding: .day, value: offset, to: today)!
        return calendar.date(byAdding: .hour, value: hour, to: date)!
    }

    private func input(workouts: [ReportWorkoutRow] = [], days: [ReportDayRow] = []) -> ProgressReportInput {
        ProgressReportInput(
            periodDays: 7,
            start: day(-6, hour: 0),
            goals: Goals(),
            insights: [ProgressInsight(kind: .good, text: "Белка достаточно.")],
            weightAverage: 101.5,
            weightChange: -0.8,
            waistLast: nil,
            waistChange: nil,
            workouts: workouts,
            days: days,
            averageSteps: nil
        )
    }

    func testDayRowsGroupByDayAndSkipOldEntries() {
        let meals = [
            MealEntry(date: day(-10), mealType: .lunch, name: "Старое", grams: 100, nutrition: NutritionValues(kcal: 999, protein: 0, fat: 0, carbs: 0)),
            MealEntry(date: day(-1, hour: 8), mealType: .breakfast, name: "Каша", grams: 200, nutrition: NutritionValues(kcal: 300, protein: 10, fat: 5, carbs: 50)),
            MealEntry(date: day(-1, hour: 19), mealType: .dinner, name: "Курица", grams: 150, nutrition: NutritionValues(kcal: 250, protein: 40, fat: 8, carbs: 0)),
            MealEntry(date: day(0), mealType: .lunch, name: "Суп", grams: 300, nutrition: NutritionValues(kcal: 200, protein: 12, fat: 6, carbs: 20))
        ]
        let rows = ProgressReport.dayRows(meals, since: day(-6, hour: 0))
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first?.day, calendar.startOfDay(for: day(-1)))
        XCTAssertEqual(rows.first?.values.kcal ?? 0, 550, accuracy: 0.01)
        XCTAssertEqual(rows.first?.values.protein ?? 0, 50, accuracy: 0.01)
        XCTAssertEqual(rows.last?.values.kcal ?? 0, 200, accuracy: 0.01)
    }

    func testContentHasSectionsAndTables() {
        let content = ProgressReport.content(input(
            workouts: [
                ReportWorkoutRow(date: day(-1), title: "Тренировка B", sets: 12, volume: 5400),
                ReportWorkoutRow(date: day(-4), title: "", sets: 10, volume: 4000)
            ],
            days: [ReportDayRow(day: day(-1, hour: 0), values: NutritionValues(kcal: 2500, protein: 180, fat: 70, carbs: 260))]
        ))
        XCTAssertEqual(content.title, "Отчёт за 7 дней")
        XCTAssertEqual(content.sections.map(\.title), ["Выводы", "Тело", "Питание", "Тренировки"])
        XCTAssertEqual(content.sections[0].bullets, ["✓ Белка достаточно."])
        XCTAssertEqual(content.sections[1].facts.count, 2, "без талии и шагов — только вес")

        let nutrition = content.sections[2]
        XCTAssertEqual(nutrition.facts.first?.value, "1 из 7")
        XCTAssertEqual(nutrition.table?.rows.count, 1)

        let training = content.sections[3]
        XCTAssertEqual(training.facts.first?.value, "2")
        let rows = training.table?.rows ?? []
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first?[1], "Тренировка", "старые раньше, пустое название заменено")
        XCTAssertEqual(rows.last?[1], "Тренировка B")
        XCTAssertTrue(content.footer.contains("не медицинское заключение"))
    }

    func testEmptyPeriodShowsNotes() {
        var empty = input()
        empty.insights = []
        empty.weightAverage = nil
        let content = ProgressReport.content(empty)
        XCTAssertEqual(content.sections.map(\.title), ["Питание", "Тренировки"])
        XCTAssertNil(content.sections[0].table)
        XCTAssertEqual(content.sections[0].note, "За период записей о еде нет.")
        XCTAssertEqual(content.sections[1].note, "За период тренировок нет.")
    }

    func testFileName() {
        var components = DateComponents()
        components.year = 2026; components.month = 12; components.day = 4; components.hour = 12
        let date = Calendar(identifier: .gregorian).date(from: components)!
        XCTAssertEqual(ProgressReport.fileName(periodDays: 30, now: date), "FitLevel-отчёт-30дн-2026-12-04.pdf")
    }

    func testRendererMakesMultiPagePDF() {
        let days = (0..<90).map { ReportDayRow(day: day(-$0, hour: 0), values: NutritionValues(kcal: 2000, protein: 150, fat: 60, carbs: 200)) }
        var long = input(days: days)
        long.periodDays = 90
        let data = ProgressReportRenderer.pdf(ProgressReport.content(long))
        XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "%PDF")
        let document = CGPDFDocument(CGDataProvider(data: data as CFData)!)
        XCTAssertGreaterThan(document?.numberOfPages ?? 0, 1, "90 дней не помещаются на одну страницу")
    }
}
