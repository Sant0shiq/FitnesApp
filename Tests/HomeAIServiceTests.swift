import XCTest
import SwiftData
@testable import FitnessApp

/// AI на домашнем ПК: адрес, запрос к Ollama, разбор и проверка ответа модели. Без настоящей сети.
@MainActor
final class HomeAIServiceTests: XCTestCase {
    override func tearDown() {
        StubURLProtocol.handler = nil
        super.tearDown()
    }

    private func stubbedClient() -> HomeAIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return HomeAIClient(
            baseURL: URL(string: "https://pc.tail1234.ts.net")!,
            model: "qwen2.5vl:7b",
            session: URLSession(configuration: configuration)
        )
    }

    nonisolated private static func pngData() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800)).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
        }.pngData()!
    }

    nonisolated private static func chatResponse(_ content: String) -> Data {
        try! JSONSerialization.data(withJSONObject: ["message": ["role": "assistant", "content": content], "done": true])
    }

    // MARK: - Адрес

    func testOnlyHttpsAddressesAreAccepted() {
        XCTAssertEqual(HomeAIConfig.validatedURL(" https://pc.tail1234.ts.net/ ")?.absoluteString, "https://pc.tail1234.ts.net")
        XCTAssertNil(HomeAIConfig.validatedURL("http://192.168.1.5:11434"))
        XCTAssertNil(HomeAIConfig.validatedURL("pc.tail1234.ts.net"))
        XCTAssertNil(HomeAIConfig.validatedURL(""))
        XCTAssertNil(HomeAIConfig.validatedURL("https://pc.ts.net?key=1"))
    }

    func testDefaultsAreUsedWhenNothingIsSet() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "HomeAIServiceTests"))
        defaults.removePersistentDomain(forName: "HomeAIServiceTests")
        XCTAssertFalse(HomeAIConfig.isConfigured(defaults))
        XCTAssertEqual(HomeAIConfig.model(defaults), HomeAIConfig.defaultModel)
        XCTAssertThrowsError(try HomeAIClient.fromSettings(defaults)) { error in
            XCTAssertEqual(error as? HomeAIError, .notConfigured)
        }

        defaults.set("https://pc.tail1234.ts.net", forKey: HomeAIConfig.urlKey)
        defaults.set(" llava:13b ", forKey: HomeAIConfig.modelKey)
        let client = try HomeAIClient.fromSettings(defaults)
        XCTAssertEqual(client.model, "llava:13b")
        defaults.removePersistentDomain(forName: "HomeAIServiceTests")
    }

    // MARK: - Запрос

    func testChatRequestCarriesModelPromptAndImage() throws {
        let client = stubbedClient()
        let request = try client.makeChatRequest(imageJPEG: Data([0xFF, 0xD8, 0xFF]))

        XCTAssertEqual(request.url?.absoluteString, "https://pc.tail1234.ts.net/api/chat")
        XCTAssertEqual(request.httpMethod, "POST")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "qwen2.5vl:7b")
        XCTAssertEqual(body["stream"] as? Bool, false)
        let message = try XCTUnwrap((body["messages"] as? [[String: Any]])?.first)
        XCTAssertEqual(message["images"] as? [String], [Data([0xFF, 0xD8, 0xFF]).base64EncodedString()])
        XCTAssertTrue((message["content"] as? String)?.contains("JSON") == true)
    }

    func testGuessesSendsDownscaledPhotoAndParsesAnswer() async throws {
        var sentImageSide: CGFloat = 0
        StubURLProtocol.handler = { request in
            let body = try JSONSerialization.jsonObject(with: StubURLProtocol.body(of: request)) as? [String: Any]
            let image = ((body?["messages"] as? [[String: Any]])?.first?["images"] as? [String])?.first
            if let image, let data = Data(base64Encoded: image), let decoded = UIImage(data: data) {
                sentImageSide = max(decoded.size.width, decoded.size.height) * decoded.scale
            }
            let content = #"{"items":[{"name":"Плов","grams":350,"kcal":185,"protein":6,"fat":8,"carbs":22}]}"#
            return (200, HomeAIServiceTests.chatResponse(content))
        }

        let guesses = try await stubbedClient().guesses(forImage: HomeAIServiceTests.pngData())

        XCTAssertEqual(guesses, [AIFoodGuess(name: "Плов", grams: 350, per100g: NutritionValues(kcal: 185, protein: 6, fat: 8, carbs: 22))])
        XCTAssertEqual(sentImageSide, HomeAIClient.imageMaxSide, accuracy: 1)
    }

    func testHttpErrorsAndNetworkFailuresAreReadable() async {
        StubURLProtocol.handler = { _ in (403, Data()) }
        do {
            _ = try await stubbedClient().guesses(forImage: HomeAIServiceTests.pngData())
            XCTFail("Ожидалась ошибка")
        } catch {
            XCTAssertEqual(error as? HomeAIError, .http(403))
        }

        StubURLProtocol.handler = { _ in throw URLError(.cannotConnectToHost) }
        do {
            try await stubbedClient().checkConnection()
            XCTFail("Ожидалась ошибка")
        } catch {
            XCTAssertEqual(error as? HomeAIError, .unreachable)
        }
    }

    func testCheckConnectionRequiresInstalledModel() async throws {
        StubURLProtocol.handler = { _ in
            (200, try JSONSerialization.data(withJSONObject: ["models": [["name": "qwen2.5:14b"]]]))
        }
        do {
            try await stubbedClient().checkConnection()
            XCTFail("Ожидалась ошибка")
        } catch {
            XCTAssertEqual(error as? HomeAIError, .modelMissing("qwen2.5vl:7b"))
        }

        StubURLProtocol.handler = { _ in
            (200, try JSONSerialization.data(withJSONObject: ["models": [["name": "qwen2.5:14b"], ["name": "qwen2.5vl:7b"]]]))
        }
        try await stubbedClient().checkConnection()
    }

    // MARK: - Разбор ответа модели

    func testParsingToleratesTextAroundJSONAndStringNumbers() throws {
        let content = """
        Вот ответ:
        ```json
        {"items":[{"name":" Сникерс ","grams":"50","kcal":"488","protein":8.6,"fat":23.9,"carbs":60.5}]}
        ```
        """
        let guesses = try HomeAIClient.parseGuesses(content)
        XCTAssertEqual(guesses.first?.name, "Сникерс")
        XCTAssertEqual(guesses.first?.grams, 50)
        XCTAssertEqual(guesses.first?.per100g.kcal, 488)
    }

    func testImplausibleItemsAreDroppedAndValuesClamped() throws {
        let content = """
        {"items":[
          {"name":"Вода","grams":250,"kcal":0,"protein":0,"fat":0,"carbs":0},
          {"name":"Ошибка","grams":100,"kcal":5000,"protein":10,"fat":10,"carbs":10},
          {"name":"Сумма больше 100","grams":100,"kcal":400,"protein":60,"fat":30,"carbs":40},
          {"name":"","grams":100,"kcal":100},
          {"name":"Лагман","grams":99999,"kcal":135,"protein":-3,"fat":5,"carbs":17},
          {"name":"Лагман","grams":300,"kcal":140,"protein":6,"fat":5,"carbs":17}
        ]}
        """
        let guesses = try HomeAIClient.parseGuesses(content)
        XCTAssertEqual(guesses.map(\.name), ["Лагман"])
        XCTAssertEqual(guesses.first?.grams, 2000)
        XCTAssertEqual(guesses.first?.per100g.protein, 0)
    }

    func testAtMostFiveGuessesAndGarbageIsAnError() throws {
        let items = (1...8).map { #"{"name":"Блюдо \#($0)","grams":200,"kcal":150,"protein":5,"fat":5,"carbs":20}"# }
        XCTAssertEqual(try HomeAIClient.parseGuesses(#"{"items":[\#(items.joined(separator: ","))]}"#).count, HomeAIClient.maxGuesses)
        XCTAssertEqual(try HomeAIClient.parseGuesses(#"{"items":[]}"#), [])
        XCTAssertThrowsError(try HomeAIClient.parseGuesses("не знаю"))
        XCTAssertThrowsError(try HomeAIClient.parseChatResponse(Data("{}".utf8)))
    }

    func testGuessIsMatchedToFoodFromDatabase() throws {
        let context = ModelContext(try ModelContainer(
            for: Schema(AppSchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        FoodSeeder.seedIfNeeded(in: context)
        let foods = try context.fetch(FetchDescriptor<Food>())
        func guess(_ name: String) -> AIFoodGuess {
            AIFoodGuess(name: name, grams: 300, per100g: NutritionValues(kcal: 100, protein: 1, fat: 1, carbs: 1))
        }

        XCTAssertEqual(HomeAIClient.matchingFood(for: guess("плов узбекский"), in: foods)?.name, "Плов узбекский (примерно)")
        XCTAssertEqual(HomeAIClient.matchingFood(for: guess("Сникерс"), in: foods)?.name, "Сникерс (батончик)")
        XCTAssertEqual(HomeAIClient.matchingFood(for: guess("Мёд"), in: foods)?.name, "Мёд")
        XCTAssertNil(HomeAIClient.matchingFood(for: guess("Бешбармак"), in: foods))
    }
}

/// Подменяет сеть в тестах: ответ задаётся `handler`.
final class StubURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (status, data) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    /// Тело запроса: URLSession передаёт его потоком, а не в `httpBody`.
    static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }
}
