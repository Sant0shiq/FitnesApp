import Foundation

/// Настройки AI на домашнем ПК. Хранятся в UserDefaults (это настройка устройства,
/// а не данные дневника), поэтому схема базы не меняется.
enum HomeAIConfig {
    static let urlKey = "homeAI.url"
    static let modelKey = "homeAI.model"
    static let defaultModel = "qwen2.5vl:7b"

    /// Адрес сервера Ollama, например `https://pc.tail1234.ts.net`. nil — не настроено.
    static func serverURL(_ defaults: UserDefaults = .standard) -> URL? {
        validatedURL(defaults.string(forKey: urlKey) ?? "")
    }

    static func model(_ defaults: UserDefaults = .standard) -> String {
        let value = (defaults.string(forKey: modelKey) ?? "").trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? defaultModel : value
    }

    static func isConfigured(_ defaults: UserDefaults = .standard) -> Bool {
        serverURL(defaults) != nil
    }

    /// Только https: без шифрования фото еды шло бы по сети открытым текстом.
    /// Через `tailscale serve` у домашнего ПК есть https-адрес с настоящим сертификатом.
    static func validatedURL(_ text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.query == nil
        else { return nil }
        return url
    }
}

/// Вариант еды, который предложила модель. Значения — оценка, их подтверждает пользователь.
struct AIFoodGuess: Equatable, Identifiable {
    let name: String
    /// Примерный вес порции на фото, г.
    let grams: Double
    /// КБЖУ на 100 г.
    let per100g: NutritionValues
    var id: String { name }
}

enum HomeAIError: LocalizedError, Equatable {
    case notConfigured
    case unreachable
    case http(Int)
    case modelMissing(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "AI на домашнем ПК не настроен: «Ещё → Настройки → AI на домашнем ПК»."
        case .unreachable:
            return "ПК не отвечает. Проверьте, что он включён, Ollama запущена, а на iPhone включён Tailscale."
        case .http(let code):
            return "ПК ответил ошибкой \(code). Если 403 — см. инструкцию: OLLAMA_HOST."
        case .modelMissing(let model):
            return "На ПК нет модели «\(model)». Установите: ollama pull \(model)"
        case .badResponse:
            return "Модель ответила непонятно. Попробуйте ещё раз или найдите блюдо в поиске."
        }
    }
}

/// Запросы к Ollama на домашнем ПК пользователя: фото еды → варианты с оценкой КБЖУ.
/// Ключей и платных сервисов нет: модель работает на ПК пользователя, фото идёт только туда
/// (через https) и в приложении не сохраняется. Ответ модели проверяется и ограничивается,
/// в дневник ничего не пишется без подтверждения пользователя.
struct HomeAIClient {
    let baseURL: URL
    let model: String
    var session: URLSession = HomeAIClient.makeSession()

    static let maxGuesses = 5
    /// Фото уменьшается перед отправкой: модели хватает, а запрос проходит быстрее.
    static let imageMaxSide: CGFloat = 1024

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        // Модель на ПК может думать долго, особенно при первом запуске.
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 240
        return URLSession(configuration: configuration)
    }

    static func fromSettings(_ defaults: UserDefaults = .standard) throws -> HomeAIClient {
        guard let url = HomeAIConfig.serverURL(defaults) else { throw HomeAIError.notConfigured }
        return HomeAIClient(baseURL: url, model: HomeAIConfig.model(defaults))
    }

    static let prompt = """
    На фото еда. Определи, что это, и оцени порцию. Ответь только JSON без пояснений:
    {"items":[{"name":"название по-русски","grams":300,"kcal":180,"protein":6,"fat":7,"carbs":23}]}
    Где grams — примерный вес порции на фото в граммах, а kcal, protein, fat, carbs — на 100 г.
    Дай от 1 до 5 вариантов, самый вероятный первым. Называй блюда так, как их называют в России
    и Узбекистане (плов, шурпа, лагман, сникерс). Если еды на фото нет — верни {"items":[]}.
    """

    /// Есть ли связь с ПК и установлена ли модель.
    func checkConnection() async throws {
        let (data, response) = try await send(URLRequest(url: baseURL.appendingPathComponent("api/tags")))
        try Self.check(response)
        struct Tags: Decodable { struct Model: Decodable { let name: String }; let models: [Model] }
        guard let tags = try? JSONDecoder().decode(Tags.self, from: data) else { throw HomeAIError.badResponse }
        let wanted = model.lowercased()
        let names = tags.models.map { $0.name.lowercased() }
        // «qwen2.5vl» без тега Ollama хранит как «qwen2.5vl:latest».
        guard names.contains(wanted) || names.contains(wanted + ":latest") else {
            throw HomeAIError.modelMissing(model)
        }
    }

    /// Варианты еды на фото.
    func guesses(forImage imageData: Data) async throws -> [AIFoodGuess] {
        let jpeg = try ProgressPhotoService.prepareImageData(imageData, maxPixelSide: Self.imageMaxSide)
        let (data, response) = try await send(try makeChatRequest(imageJPEG: jpeg))
        try Self.check(response)
        return try Self.parseChatResponse(data)
    }

    // MARK: - Запрос и ответ (проверяются тестами без сети)

    func makeChatRequest(imageJPEG: Data) throws -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "model": model,
            "stream": false,
            "format": "json",
            "options": ["temperature": 0.2],
            "messages": [[
                "role": "user",
                "content": Self.prompt,
                "images": [imageJPEG.base64EncodedString()]
            ]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// Разбирает ответ `/api/chat`. Значения ограничиваются разумными границами,
    /// неправдоподобные варианты отбрасываются.
    static func parseChatResponse(_ data: Data) throws -> [AIFoodGuess] {
        struct Chat: Decodable { struct Message: Decodable { let content: String }; let message: Message }
        guard let chat = try? JSONDecoder().decode(Chat.self, from: data) else { throw HomeAIError.badResponse }
        return try parseGuesses(chat.message.content)
    }

    static func parseGuesses(_ content: String) throws -> [AIFoodGuess] {
        // Модель иногда оборачивает JSON в ```json … ``` или добавляет текст вокруг.
        guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}"), start < end,
              let json = String(content[start...end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let items = object["items"] as? [[String: Any]]
        else { throw HomeAIError.badResponse }

        var result: [AIFoodGuess] = []
        for item in items {
            guard let rawName = item["name"] as? String else { continue }
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= 80, !result.contains(where: { $0.name == name }) else { continue }

            let kcal = number(item["kcal"])
            let protein = number(item["protein"])
            let fat = number(item["fat"])
            let carbs = number(item["carbs"])
            guard let kcal, (1...900).contains(kcal) else { continue }
            let macros = [protein ?? 0, fat ?? 0, carbs ?? 0].map { min(max($0, 0), 100) }
            guard macros.reduce(0, +) <= 100.5 else { continue }

            let grams = min(max(number(item["grams"]) ?? 100, 1), 2000)
            result.append(AIFoodGuess(
                name: name,
                grams: grams.rounded(),
                per100g: NutritionValues(kcal: kcal, protein: macros[0], fat: macros[1], carbs: macros[2])
            ))
            if result.count == maxGuesses { break }
        }
        return result
    }

    /// Продукт из базы с тем же названием (без учёта регистра и пометок в скобках) — его значения надёжнее.
    static func matchingFood(for guess: AIFoodGuess, in foods: [Food]) -> Food? {
        let wanted = simplified(guess.name)
        guard !wanted.isEmpty else { return nil }
        return foods.first { simplified($0.name) == wanted }
            ?? foods.first { simplified($0.name).hasPrefix(wanted + " ") }
    }

    private static func simplified(_ name: String) -> String {
        var text = name.lowercased().replacingOccurrences(of: "ё", with: "е")
        if let bracket = text.firstIndex(of: "(") { text = String(text[..<bracket]) }
        return text.trimmingCharacters(in: .whitespaces)
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value.isFinite ? value : nil }
        if let value = value as? Int { return Double(value) }
        if let value = value as? String { return NumberParser.parse(value) }
        return nil
    }

    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw HomeAIError.unreachable
        }
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw HomeAIError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw HomeAIError.http(http.statusCode) }
    }
}
