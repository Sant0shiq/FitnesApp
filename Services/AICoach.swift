import Foundation

/// Сервис, к которому подключается AI-тренер.
enum AIProvider: String, CaseIterable, Identifiable {
    case gemini, openAI, anthropic, opencode

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gemini: return "Gemini"
        case .openAI: return "Формат OpenAI"
        case .anthropic: return "Claude"
        case .opencode: return "OpenCode Zen"
        }
    }

    /// Подсказка, где взять ключ и что подходит.
    var keyHint: String {
        switch self {
        case .gemini: return "Ключ: aistudio.google.com → Get API key. На бесплатном уровне Google может использовать запросы для улучшения моделей; с включённой оплатой — нет."
        case .openAI: return "ChatGPT (OpenAI), DeepSeek, Groq, OpenRouter, домашний ПК с Ollama и другие сервисы с OpenAI-совместимым API. Укажите адрес, ключ и модель из кабинета сервиса."
        case .anthropic: return "Ключ: console.anthropic.com → API Keys. Запросы оплачиваются в кабинете Anthropic."
        case .opencode: return "Ключ: opencode.ai → войти → Zen → API Keys. Запросы оплачиваются с баланса Zen, пополнять его нужно заранее. Бесплатные модели Zen работают только в самом OpenCode, здесь нужны платные: например, deepseek-v4.1-flash (дешёвая), glm-5.3, kimi-k2.6."
        }
    }

    var defaultModel: String {
        switch self {
        case .gemini: return "gemini-3.8-flash"
        case .openAI: return ""
        case .anthropic: return "claude-haiku-5-5"
        case .opencode: return "deepseek-v4.1-flash"
        }
    }

    var keyAccount: String { "ai.key.\(rawValue)" }
    var modelDefaultsKey: String { "ai.model.\(rawValue)" }
}

/// Настройки AI-тренера: ключи — в Связке ключей, сервис, модель и адрес — в UserDefaults.
enum AICoachConfig {
    static let providerKey = "ai.provider"
    static let openAIBaseURLKey = "ai.openAI.baseURL"
    static let defaultOpenAIBaseURL = "https://api.openai.com/v1"

    static func provider(_ defaults: UserDefaults = .standard) -> AIProvider {
        AIProvider(rawValue: defaults.string(forKey: providerKey) ?? "") ?? .gemini
    }

    static func apiKey(for provider: AIProvider) -> String? {
        KeychainStore.read(account: provider.keyAccount).flatMap { $0.isEmpty ? nil : $0 }
    }

    static func model(for provider: AIProvider, _ defaults: UserDefaults = .standard) -> String {
        let value = defaults.string(forKey: provider.modelDefaultsKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return value.isEmpty ? provider.defaultModel : value
    }

    static func openAIBaseURL(_ defaults: UserDefaults = .standard) -> String {
        let value = defaults.string(forKey: openAIBaseURLKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return value.isEmpty ? defaultOpenAIBaseURL : value
    }

    /// Клиент для выбранного сервиса или ошибка, если чего-то не хватает.
    static func client(_ defaults: UserDefaults = .standard) throws -> AICoachClient {
        let provider = provider(defaults)
        guard let key = apiKey(for: provider) else { throw AICoachError.noKey }
        let model = model(for: provider, defaults)
        guard !model.isEmpty else { throw AICoachError.noModel }
        return AICoachClient(provider: provider, apiKey: key, model: model, baseURL: openAIBaseURL(defaults))
    }
}

/// Сообщение чата. Хранится только в памяти, пока открыт экран.
struct CoachMessage: Identifiable, Equatable {
    enum Role: String { case user, model }
    let id = UUID()
    let role: Role
    let text: String
}

enum AICoachError: LocalizedError, Equatable {
    case noKey
    case noModel
    case badURL
    case invalidKey
    case quota
    case unreachable
    case blocked
    case http(Int)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .noKey: return "Добавьте ключ API в настройках тренера."
        case .noModel: return "Укажите модель в настройках тренера."
        case .badURL: return "Проверьте адрес сервиса или название модели в настройках."
        case .invalidKey: return "Ключ не подходит. Проверьте его в кабинете сервиса."
        case .quota: return "Лимит запросов исчерпан или закончился баланс. Попробуйте позже."
        case .unreachable: return "Нет связи с сервисом. Проверьте интернет."
        case .blocked: return "Модель не стала отвечать на этот вопрос. Переформулируйте."
        case .http(let code): return "Сервис ответил ошибкой \(code)."
        case .badResponse: return "Не удалось прочитать ответ сервиса."
        }
    }
}

/// Запросы к выбранному сервису. Ключ всегда передаётся заголовком, не в адресе.
struct AICoachClient {
    let provider: AIProvider
    let apiKey: String
    let model: String
    var baseURL: String = AICoachConfig.defaultOpenAIBaseURL
    var session: URLSession = .shared

    static let geminiEndpoint = "https://generativelanguage.googleapis.com/v1beta/models/"
    static let anthropicEndpoint = "https://api.anthropic.com/v1/messages"
    /// OpenCode Zen: модели с OpenAI-совместимым chat/completions.
    static let opencodeBaseURL = "https://opencode.ai/inference/openai/v1"
    /// Сколько последних сообщений отправлять: хватает для контекста и не раздувает запрос.
    static let historyLimit = 12
    static let maxOutputTokens = 800

    static let systemPrompt = """
    Ты — дружелюбный тренер по питанию и тренировкам в приложении-дневнике FitLevel. Отвечай по-русски, \
    коротко и по делу: 2–6 предложений или короткий список. Опирайся на сводку данных пользователя ниже. \
    Не ставь диагнозов и не назначай лекарства; при боли, резком изменении веса или плохом самочувствии \
    советуй обратиться к врачу. Ты не можешь сам менять записи в дневнике: если нужно что-то записать, \
    подскажи, где это сделать в приложении. Не выдумывай данные, которых нет в сводке.
    """

    static func system(_ summary: String) -> String {
        systemPrompt + "\n\nСводка данных пользователя:\n" + summary
    }

    func makeRequest(history: [CoachMessage], summary: String) throws -> URLRequest {
        let recent = Array(history.suffix(Self.historyLimit))
        let url: URL
        var headers = ["Content-Type": "application/json"]
        let body: [String: Any]
        switch provider {
        case .gemini:
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))
            guard !model.isEmpty, model.unicodeScalars.allSatisfy(allowed.contains),
                  let geminiURL = URL(string: Self.geminiEndpoint + model + ":generateContent") else { throw AICoachError.badURL }
            url = geminiURL
            headers["x-goog-api-key"] = apiKey
            body = [
                "system_instruction": ["parts": [["text": Self.system(summary)]]],
                "contents": recent.map { ["role": $0.role.rawValue, "parts": [["text": $0.text]]] },
                "generationConfig": ["temperature": 0.6, "maxOutputTokens": Self.maxOutputTokens]
            ]
        case .openAI, .opencode:
            let address = provider == .opencode ? Self.opencodeBaseURL : baseURL
            let base = address.hasSuffix("/") ? String(address.dropLast()) : address
            guard let openAIURL = URL(string: base + "/chat/completions"), let scheme = openAIURL.scheme,
                  ["https", "http"].contains(scheme), openAIURL.host != nil else { throw AICoachError.badURL }
            url = openAIURL
            headers["Authorization"] = "Bearer \(apiKey)"
            if provider == .opencode { headers["User-Agent"] = "FitLevel" }
            body = [
                "model": model,
                "messages": [["role": "system", "content": Self.system(summary)]]
                    + recent.map { ["role": $0.role == .user ? "user" : "assistant", "content": $0.text] },
                "temperature": 0.6,
                "max_tokens": Self.maxOutputTokens
            ]
        case .anthropic:
            url = URL(string: Self.anthropicEndpoint)!
            headers["x-api-key"] = apiKey
            headers["anthropic-version"] = "2023-06-01"
            // Anthropic требует, чтобы диалог начинался с сообщения пользователя.
            let messages = recent.drop { $0.role != .user }
            body = [
                "model": model,
                "max_tokens": Self.maxOutputTokens,
                "system": Self.system(summary),
                "messages": messages.map { ["role": $0.role == .user ? "user" : "assistant", "content": $0.text] }
            ]
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func parse(_ provider: AIProvider, data: Data, status: Int) throws -> String {
        switch status {
        case 200..<300: break
        case 401, 403: throw AICoachError.invalidKey
        case 400 where provider == .gemini: throw AICoachError.invalidKey   // у Gemini неверный ключ = 400 API_KEY_INVALID
        case 400: throw AICoachError.badURL
        case 404: throw AICoachError.badURL
        case 402, 429: throw AICoachError.quota
        default: throw AICoachError.http(status)
        }
        let text: String
        switch provider {
        case .gemini:
            struct Response: Decodable {
                struct Candidate: Decodable {
                    struct Content: Decodable { struct Part: Decodable { let text: String? }; let parts: [Part]? }
                    let content: Content?
                    let finishReason: String?
                }
                let candidates: [Candidate]?
            }
            guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw AICoachError.badResponse }
            guard let candidate = response.candidates?.first else { throw AICoachError.blocked }
            text = (candidate.content?.parts ?? []).compactMap(\.text).joined()
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, candidate.finishReason == "SAFETY" { throw AICoachError.blocked }
        case .openAI, .opencode:
            struct Response: Decodable {
                struct Choice: Decodable { struct Message: Decodable { let content: String? }; let message: Message? }
                let choices: [Choice]?
            }
            guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw AICoachError.badResponse }
            text = response.choices?.first?.message?.content ?? ""
        case .anthropic:
            struct Response: Decodable {
                struct Block: Decodable { let type: String; let text: String? }
                let content: [Block]?
                let stop_reason: String?
            }
            guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw AICoachError.badResponse }
            text = (response.content ?? []).filter { $0.type == "text" }.compactMap(\.text).joined()
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, response.stop_reason == "refusal" { throw AICoachError.blocked }
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AICoachError.badResponse }
        return trimmed
    }

    func reply(history: [CoachMessage], summary: String) async throws -> String {
        let request = try makeRequest(history: history, summary: summary)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AICoachError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw AICoachError.badResponse }
        return try Self.parse(provider, data: data, status: http.statusCode)
    }
}

/// Данные для сводки — без SwiftData, чтобы сводку было легко проверить тестом.
struct CoachSummaryInput {
    var goals: Goals
    var today: NutritionValues
    /// Калории по дням за последние 7 дней (только дни с записями).
    var weekKcal: [Double]
    var weekProtein: [Double]
    var workoutsWeek: Int
    var lastWorkoutTitle: String? = nil
    var weightNow: Double? = nil
    var weightMonthAgo: Double? = nil
    var waistNow: Double? = nil
    var stepsToday: Int? = nil
    /// Калории за прошедшие дни против поддержания — совет по нагрузке.
    var fuel: FuelCheck? = nil
}

/// Сводка, которая уходит в выбранный AI-сервис. Только цифры и названия тренировок: без фото, заметок и имени.
enum CoachSummary {
    static func make(_ input: CoachSummaryInput) -> String {
        var lines: [String] = []
        let g = input.goals
        lines.append("Норма в день: \(g.calories) ккал, белок \(g.protein) г, жиры \(g.fat) г, углеводы \(g.carbs) г.")
        lines.append("Сегодня съедено: \(Fmt.int(input.today.kcal)) ккал, белок \(Fmt.int(input.today.protein)) г, жиры \(Fmt.int(input.today.fat)) г, углеводы \(Fmt.int(input.today.carbs)) г.")
        if !input.weekKcal.isEmpty {
            let kcal = input.weekKcal.reduce(0, +) / Double(input.weekKcal.count)
            let protein = input.weekProtein.isEmpty ? 0 : input.weekProtein.reduce(0, +) / Double(input.weekProtein.count)
            lines.append("За 7 дней (дней с записями: \(input.weekKcal.count)): в среднем \(Fmt.int(kcal)) ккал и \(Fmt.int(protein)) г белка в день.")
        } else {
            lines.append("За 7 дней еда не записывалась.")
        }
        var training = "Тренировок за 7 дней: \(input.workoutsWeek)."
        if let title = input.lastWorkoutTitle { training += " Последняя: \(title)." }
        lines.append(training)
        if let now = input.weightNow {
            var weight = "Вес: \(Fmt.kg(now))"
            if let before = input.weightMonthAgo { weight += ", за месяц \(Fmt.signedKg(now - before))" }
            lines.append(weight + ".")
        }
        if let waist = input.waistNow { lines.append("Талия: \(Fmt.cm(waist)).") }
        if let steps = input.stepsToday { lines.append("Шаги сегодня: \(Fmt.int(steps)).") }
        if let line = input.fuel?.coachLine { lines.append(line) }
        return lines.joined(separator: "\n")
    }
}
