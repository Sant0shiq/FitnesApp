import Foundation

/// Настройки AI-тренера: ключ — в Связке ключей, модель — в UserDefaults.
enum GeminiConfig {
    static let keyAccount = "gemini.apiKey"
    static let modelKey = "gemini.model"
    static let defaultModel = "gemini-3.8-flash"

    static var apiKey: String? {
        KeychainStore.read(account: keyAccount).flatMap { $0.isEmpty ? nil : $0 }
    }

    static func model(_ defaults: UserDefaults = .standard) -> String {
        let value = defaults.string(forKey: modelKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return value.isEmpty ? defaultModel : value
    }
}

/// Сообщение чата. Хранится только в памяти, пока открыт экран.
struct CoachMessage: Identifiable, Equatable {
    enum Role: String { case user, model }
    let id = UUID()
    let role: Role
    let text: String
}

enum GeminiError: LocalizedError, Equatable {
    case noKey
    case invalidKey
    case quota
    case unreachable
    case blocked
    case http(Int)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .noKey: return "Добавьте ключ Gemini API в настройках тренера."
        case .invalidKey: return "Ключ не подходит. Проверьте его в Google AI Studio."
        case .quota: return "Лимит бесплатных запросов исчерпан. Попробуйте позже."
        case .unreachable: return "Нет связи с Gemini. Проверьте интернет."
        case .blocked: return "Gemini не стал отвечать на этот вопрос. Переформулируйте."
        case .http(let code): return "Gemini ответил ошибкой \(code)."
        case .badResponse: return "Не удалось прочитать ответ Gemini."
        }
    }
}

/// Запросы к Gemini API (generateContent). Ключ передаётся заголовком, не в адресе.
struct GeminiClient {
    let apiKey: String
    let model: String
    var session: URLSession = .shared

    static let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/"
    /// Сколько последних сообщений отправлять: хватает для контекста и не раздувает запрос.
    static let historyLimit = 12

    static let systemPrompt = """
    Ты — дружелюбный тренер по питанию и тренировкам в приложении-дневнике Forma. Отвечай по-русски, \
    коротко и по делу: 2–6 предложений или короткий список. Опирайся на сводку данных пользователя ниже. \
    Не ставь диагнозов и не назначай лекарства; при боли, резком изменении веса или плохом самочувствии \
    советуй обратиться к врачу. Ты не можешь сам менять записи в дневнике: если нужно что-то записать, \
    подскажи, где это сделать в приложении. Не выдумывай данные, которых нет в сводке.
    """

    func makeRequest(history: [CoachMessage], summary: String) throws -> URLRequest {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))
        guard !model.isEmpty, model.unicodeScalars.allSatisfy(allowed.contains),
              let url = URL(string: Self.endpoint + model + ":generateContent") else { throw GeminiError.http(404) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let contents = history.suffix(Self.historyLimit).map { message -> [String: Any] in
            ["role": message.role.rawValue, "parts": [["text": message.text]]]
        }
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": Self.systemPrompt + "\n\nСводка данных пользователя:\n" + summary]]],
            "contents": contents,
            "generationConfig": ["temperature": 0.6, "maxOutputTokens": 800]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func parse(data: Data, status: Int) throws -> String {
        switch status {
        case 200..<300: break
        case 400, 401, 403:
            // 400 с API_KEY_INVALID тоже означает неверный ключ.
            throw GeminiError.invalidKey
        case 429: throw GeminiError.quota
        default: throw GeminiError.http(status)
        }
        struct Response: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable { struct Part: Decodable { let text: String? }; let parts: [Part]? }
                let content: Content?
                let finishReason: String?
            }
            let candidates: [Candidate]?
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw GeminiError.badResponse }
        guard let candidate = response.candidates?.first else { throw GeminiError.blocked }
        let text = (candidate.content?.parts ?? []).compactMap(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { throw candidate.finishReason == "SAFETY" ? GeminiError.blocked : GeminiError.badResponse }
        return text
    }

    func reply(history: [CoachMessage], summary: String) async throws -> String {
        let request = try makeRequest(history: history, summary: summary)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GeminiError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw GeminiError.badResponse }
        return try Self.parse(data: data, status: http.statusCode)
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
}

/// Сводка, которая уходит в Gemini. Только цифры и названия тренировок: без фото, заметок и имени.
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
        return lines.joined(separator: "\n")
    }
}
