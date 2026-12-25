import XCTest
@testable import FitnessApp

/// AI-тренер: запросы к Gemini, OpenAI-совместимым сервисам и Claude, разбор ответов и ошибок, сводка данных.
final class AICoachTests: XCTestCase {
    private func history(_ count: Int) -> [CoachMessage] {
        (0..<count).map { CoachMessage(role: $0 % 2 == 0 ? .user : .model, text: "m\($0)") }
    }

    private func body(_ request: URLRequest) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
    }

    func testGeminiRequestPutsKeyInHeaderAndSummaryInSystemInstruction() throws {
        let client = AICoachClient(provider: .gemini, apiKey: "test-key", model: "gemini-test")
        let request = try client.makeRequest(history: history(20), summary: "Норма 2500")
        XCTAssertEqual(request.url?.absoluteString, "https://generativelanguage.googleapis.com/v1beta/models/gemini-test:generateContent")
        XCTAssertFalse(request.url!.absoluteString.contains("test-key"), "ключ не в адресе")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "test-key")
        let json = try body(request)
        let contents = try XCTUnwrap(json["contents"] as? [[String: Any]])
        XCTAssertEqual(contents.count, AICoachClient.historyLimit)
        XCTAssertEqual((contents.last?["parts"] as? [[String: String]])?.first?["text"], "m19")
        let system = try XCTUnwrap(json["system_instruction"] as? [String: Any])
        let text = try XCTUnwrap((system["parts"] as? [[String: String]])?.first?["text"])
        XCTAssertTrue(text.contains("Норма 2500"))
        XCTAssertTrue(text.contains("Не ставь диагнозов"))
    }

    func testGeminiRejectsStrangeModelName() {
        let client = AICoachClient(provider: .gemini, apiKey: "k", model: "a/b:c")
        XCTAssertThrowsError(try client.makeRequest(history: history(1), summary: "")) { XCTAssertEqual($0 as? AICoachError, .badURL) }
    }

    func testOpenAIRequestUsesBearerAndSystemMessageFirst() throws {
        let client = AICoachClient(provider: .openAI, apiKey: "sk-test", model: "gpt-test", baseURL: "https://api.example.com/v1/")
        let request = try client.makeRequest(history: history(3), summary: "Норма 2500")
        XCTAssertEqual(request.url?.absoluteString, "https://api.example.com/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        let json = try body(request)
        XCTAssertEqual(json["model"] as? String, "gpt-test")
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        XCTAssertEqual(messages.count, 4)
        XCTAssertEqual(messages.first?["role"], "system")
        XCTAssertTrue(messages.first?["content"]?.contains("Норма 2500") == true)
        XCTAssertEqual(messages[1]["role"], "user")
        XCTAssertEqual(messages[2]["role"], "assistant")
    }

    func testOpenAIRejectsBadBaseURL() {
        for base in ["", "api.example.com", "ftp://example.com"] {
            let client = AICoachClient(provider: .openAI, apiKey: "k", model: "m", baseURL: base)
            XCTAssertThrowsError(try client.makeRequest(history: history(1), summary: ""), base) { XCTAssertEqual($0 as? AICoachError, .badURL) }
        }
    }

    func testOpenCodeZenUsesFixedAddressAndIgnoresCustomBaseURL() throws {
        let client = AICoachClient(provider: .opencode, apiKey: "zen-key", model: AIProvider.opencode.defaultModel, baseURL: "https://api.example.com/v1")
        let request = try client.makeRequest(history: history(2), summary: "Норма 2500")
        XCTAssertEqual(request.url?.absoluteString, "https://opencode.ai/inference/openai/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer zen-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "FitLevel")
        let json = try body(request)
        XCTAssertEqual(json["model"] as? String, "deepseek-v4.1-flash")
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        XCTAssertEqual(messages.first?["role"], "system")
        XCTAssertEqual(messages.count, 3)
        let reply = #"{"choices":[{"message":{"role":"assistant","content":"Ок"}}]}"#
        XCTAssertEqual(try AICoachClient.parse(.opencode, data: Data(reply.utf8), status: 200), "Ок")
        XCTAssertThrowsError(try AICoachClient.parse(.opencode, data: Data(), status: 401)) { XCTAssertEqual($0 as? AICoachError, .invalidKey) }
    }

    func testEveryProviderHasOwnKeySlot() {
        let accounts = AIProvider.allCases.map(\.keyAccount)
        XCTAssertEqual(Set(accounts).count, accounts.count)
        XCTAssertEqual(AIProvider.opencode.keyAccount, "ai.key.opencode")
    }

    func testAnthropicRequestHeadersAndFirstMessageIsUser() throws {
        let client = AICoachClient(provider: .anthropic, apiKey: "ant-key", model: "claude-test")
        // 13 сообщений: после обрезки до 12 первым окажется ответ модели, его надо отбросить.
        let request = try client.makeRequest(history: history(13), summary: "Норма 2500")
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "ant-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let json = try body(request)
        XCTAssertTrue((json["system"] as? String)?.contains("Норма 2500") == true)
        let messages = try XCTUnwrap(json["messages"] as? [[String: String]])
        XCTAssertEqual(messages.first?["role"], "user")
        XCTAssertEqual(messages.count, 11)
        XCTAssertEqual(messages.last?["content"], "m12")
    }

    func testParseGeminiJoinsTextParts() throws {
        let json = #"{"candidates":[{"content":{"parts":[{"text":"Съешьте "},{"text":"творог."}],"role":"model"},"finishReason":"STOP"}]}"#
        XCTAssertEqual(try AICoachClient.parse(.gemini, data: Data(json.utf8), status: 200), "Съешьте творог.")
    }

    func testParseOpenAI() throws {
        let json = #"{"choices":[{"index":0,"message":{"role":"assistant","content":" Добавьте белка. "}}]}"#
        XCTAssertEqual(try AICoachClient.parse(.openAI, data: Data(json.utf8), status: 200), "Добавьте белка.")
    }

    func testParseAnthropic() throws {
        let json = #"{"content":[{"type":"text","text":"Пейте воду."}],"stop_reason":"end_turn"}"#
        XCTAssertEqual(try AICoachClient.parse(.anthropic, data: Data(json.utf8), status: 200), "Пейте воду.")
        let refusal = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try AICoachClient.parse(.anthropic, data: Data(refusal.utf8), status: 200)) { XCTAssertEqual($0 as? AICoachError, .blocked) }
    }

    func testParseErrors() {
        func expect(_ provider: AIProvider, _ status: Int, body: String = "", _ error: AICoachError, line: UInt = #line) {
            XCTAssertThrowsError(try AICoachClient.parse(provider, data: Data(body.utf8), status: status), line: line) {
                XCTAssertEqual($0 as? AICoachError, error, line: line)
            }
        }
        expect(.gemini, 400, .invalidKey)
        expect(.openAI, 400, .badURL)
        expect(.openAI, 401, .invalidKey)
        expect(.anthropic, 403, .invalidKey)
        expect(.openAI, 404, .badURL)
        expect(.openAI, 402, .quota)
        expect(.gemini, 429, .quota)
        expect(.anthropic, 500, .http(500))
        expect(.gemini, 200, body: #"{"candidates":[]}"#, .blocked)
        expect(.gemini, 200, body: #"{"candidates":[{"finishReason":"SAFETY"}]}"#, .blocked)
        expect(.gemini, 200, body: "oops", .badResponse)
        expect(.openAI, 200, body: #"{"choices":[]}"#, .badResponse)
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
