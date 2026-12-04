import XCTest
@testable import FitnessApp

/// AI-тренер: запрос к Gemini, разбор ответа и ошибок, сводка данных.
final class GeminiCoachTests: XCTestCase {
    private let client = GeminiClient(apiKey: "test-key", model: "gemini-test")

    func testRequestPutsKeyInHeaderAndSummaryInSystemInstruction() throws {
        let history = (0..<20).map { CoachMessage(role: $0 % 2 == 0 ? .user : .model, text: "m\($0)") }
        let request = try client.makeRequest(history: history, summary: "Норма 2500")
        XCTAssertEqual(request.url?.absoluteString, "https://generativelanguage.googleapis.com/v1beta/models/gemini-test:generateContent")
        XCTAssertFalse(request.url!.absoluteString.contains("test-key"), "ключ не в адресе")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-key")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let contents = try XCTUnwrap(body["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.count, GeminiClient.historyLimit)
        XCTAssertEqual((contents.last?["parts"] as? [[String: String]])?.first?["text"], "m19")
        let system = try XCTUnwrap(body["system_instruction"] as? [String: Any])
        let text = try XCTUnwrap((system["parts"] as? [[String: String]])?.first?["text"])
        XCTAssertTrue(text.contains("Норма 2500"))
        XCTAssertTrue(text.contains("Не ставь диагнозов"))
    }

    func testParseJoinsTextParts() throws {
        let json = #"{"candidates":[{"content":{"parts":[{"text":"Съешьте "},{"text":"творог."}],"role":"model"},"finishReason":"STOP"}]}"#
        XCTAssertEqual(try GeminiClient.parse(data: Data(json.utf8), status: 200), "Съешьте творог.")
    }

    func testParseErrors() {
        XCTAssertThrowsError(try GeminiClient.parse(data: Data(), status: 400)) { XCTAssertEqual($0 as? GeminiError, .invalidKey) }
        XCTAssertThrowsError(try GeminiClient.parse(data: Data(), status: 429)) { XCTAssertEqual($0 as? GeminiError, .quota) }
        XCTAssertThrowsError(try GeminiClient.parse(data: Data(), status: 500)) { XCTAssertEqual($0 as? GeminiError, .http(500)) }
        XCTAssertThrowsError(try GeminiClient.parse(data: Data(#"{"candidates":[]}"#.utf8), status: 200)) { XCTAssertEqual($0 as? GeminiError, .blocked) }
        let safety = #"{"candidates":[{"finishReason":"SAFETY"}]}"#
        XCTAssertThrowsError(try GeminiClient.parse(data: Data(safety.utf8), status: 200)) { XCTAssertEqual($0 as? GeminiError, .blocked) }
        XCTAssertThrowsError(try GeminiClient.parse(data: Data("oops".utf8), status: 200)) { XCTAssertEqual($0 as? GeminiError, .badResponse) }
    }

    func testSummaryHasNumbersOnly() {
        let input = CoachSummaryInput(
            goals: Goals(settings: nil),
            today: NutritionValues(kcal: 1200, protein: 90, fat: 40, carbs: 120),
            weekKcal: [2000, 2400],
            weekProtein: [150, 170],
            workoutsWeek: 3,
            lastWorkoutTitle: "Ноги",
            weightNow: 101.5,
            weightMonthAgo: 104,
            waistNow: 98,
            stepsToday: 8000
        )
        let text = CoachSummary.make(input)
        XCTAssertTrue(text.contains("Сегодня съедено: 1"))
        XCTAssertTrue(text.contains("в среднем 2"))
        XCTAssertTrue(text.contains("Тренировок за 7 дней: 3. Последняя: Ноги."))
        XCTAssertTrue(text.contains("за месяц"))
        let empty = CoachSummary.make(CoachSummaryInput(goals: Goals(settings: nil), today: .zero, weekKcal: [], weekProtein: [], workoutsWeek: 0))
        XCTAssertTrue(empty.contains("еда не записывалась"))
        XCTAssertFalse(empty.contains("Вес"))
    }
}
