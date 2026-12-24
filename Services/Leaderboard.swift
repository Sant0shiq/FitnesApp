import Foundation

// Общий рейтинг охотников между разными людьми (каждый на своём телефоне).
// База SwiftData не меняется: профиль игрока хранится в UserDefaults, секрет — в Связке ключей.
// На сервер уходит только то, что перечислено в `LeaderboardScore` (ник, страна, герой и цифры «Системы»):
// ни веса, ни еды, ни фото, ни данных Здоровья.

/// Профиль игрока для рейтинга. Один на телефон.
struct CompetitorProfile: Codable, Equatable {
    /// Случайный идентификатор, не связан с устройством и Apple ID.
    var id: String
    var nickname: String
    /// Код страны ISO 3166-1 (UZ, KZ, RU…).
    var countryCode: String
    /// Согласие отправлять результаты. Без него ничего не уходит с телефона.
    var sharing: Bool

    static func new(nickname: String, countryCode: String) -> CompetitorProfile {
        CompetitorProfile(id: UUID().uuidString.lowercased(), nickname: nickname,
                          countryCode: countryCode.uppercased(), sharing: false)
    }
}

enum NicknameRule {
    static let minLength = 3
    static let maxLength = 20

    enum Problem: Equatable { case tooShort, tooLong, badCharacters }

    /// Ник: 3–20 знаков, буквы любых алфавитов, цифры, пробел, «_», «-», «.».
    static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }

    static func problem(_ raw: String) -> Problem? {
        let nick = normalize(raw)
        if nick.count < minLength { return .tooShort }
        if nick.count > maxLength { return .tooLong }
        let allowed = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " _-."))
        if nick.unicodeScalars.contains(where: { !allowed.contains($0) }) { return .badCharacters }
        return nil
    }

    static func message(_ problem: Problem) -> String {
        switch problem {
        case .tooShort: return "Минимум \(minLength) знака"
        case .tooLong: return "Не длиннее \(maxLength) знаков"
        case .badCharacters: return "Только буквы, цифры, пробел, «_», «-» и «.»"
        }
    }
}

/// Что именно уходит на сервер. Больше ничего.
struct LeaderboardScore: Codable, Equatable {
    let id: String
    let nickname: String
    let country: String
    let heroID: String
    let level: Int
    let rank: String
    let totalXP: Int
    let questStreak: Int

    init(profile: CompetitorProfile, hunter: HunterProfile, heroID: String) {
        id = profile.id
        nickname = NicknameRule.normalize(profile.nickname)
        country = profile.countryCode.uppercased()
        self.heroID = heroID
        level = hunter.level
        rank = hunter.rank.rawValue
        totalXP = max(0, hunter.totalXP)
        questStreak = max(0, hunter.questStreak)
    }
}

/// Строка таблицы, как её отдаёт сервер.
struct LeaderboardEntry: Codable, Equatable, Identifiable {
    let place: Int
    let id: String
    let nickname: String
    let country: String
    let heroID: String
    let level: Int
    let rank: String
    let totalXP: Int
    /// Опыт с понедельника (по UTC). Может быть отрицательным из-за штрафов.
    let weekXP: Int
    let questStreak: Int

    var hunterRank: HunterRank { HunterRank(rawValue: rank) ?? .e }
}

struct LeaderboardPage: Codable, Equatable {
    let entries: [LeaderboardEntry]
    /// Место этого игрока, если он есть в таблице, но не попал в первую сотню.
    let me: LeaderboardEntry?
    let total: Int
}

enum LeaderboardScope: Equatable {
    case world
    case country(String)
}

enum LeaderboardPeriod: String, CaseIterable, Identifiable {
    case week, all
    var id: String { rawValue }
    var title: String { self == .week ? "Неделя" : "Всё время" }
}

enum LeaderboardError: LocalizedError, Equatable {
    case notConfigured
    case server(Int)
    case network
    case badResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Общий рейтинг ещё не подключён к серверу."
        case .server(429): return "Слишком часто. Попробуйте через минуту."
        case .server(let code): return "Сервер ответил ошибкой (\(code))."
        case .network: return "Нет связи с сервером рейтинга."
        case .badResponse: return "Сервер прислал непонятный ответ."
        }
    }
}

/// Адрес сервера рейтинга (Cloudflare Worker, код в server/leaderboard).
enum LeaderboardConfig {
    /// Адрес по умолчанию (поддомен владельца). Пустая строка — рейтинг выключен.
    static let defaultURL = "https://fitlevel.logiflow.uz"
    /// Ключ в Info.plist, которым можно переопределить адрес.
    static let infoKey = "FitLevelLeaderboardURL"

    static func baseURL(bundle: Bundle = .main) -> URL? {
        let override = bundle.object(forInfoDictionaryKey: infoKey) as? String
        return url(from: (override?.isEmpty == false) ? override! : defaultURL)
    }

    static func url(from raw: String) -> URL? {
        guard !raw.isEmpty, let url = URL(string: raw), url.scheme == "https", url.host != nil else { return nil }
        return url
    }
}

/// Хранилище профиля игрока на телефоне.
enum CompetitorStore {
    static let profileKey = "leaderboard.profile"
    static let secretAccount = "leaderboard.secret"
    static let lastSentKey = "leaderboard.lastSent"

    static func load(defaults: UserDefaults = .standard) -> CompetitorProfile? {
        guard let data = defaults.data(forKey: profileKey) else { return nil }
        return try? JSONDecoder().decode(CompetitorProfile.self, from: data)
    }

    static func save(_ profile: CompetitorProfile, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: profileKey) }
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: profileKey)
        defaults.removeObject(forKey: lastSentKey)
        defaults.removeObject(forKey: LeaderboardSync.lastSentAtKey)
        KeychainStore.delete(account: secretAccount)
    }

    /// Секрет игрока: только он может менять и удалять свою строку. На сервере хранится его хеш.
    static func secret() -> String {
        if let existing = KeychainStore.read(account: secretAccount), !existing.isEmpty { return existing }
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in bytes.indices { bytes[i] = UInt8.random(in: .min ... .max) }
        let value = bytes.map { String(format: "%02x", $0) }.joined()
        KeychainStore.save(value, account: secretAccount)
        return value
    }

    /// Последний отправленный результат: не отправляем одно и то же повторно.
    static func lastSent(defaults: UserDefaults = .standard) -> LeaderboardScore? {
        guard let data = defaults.data(forKey: lastSentKey) else { return nil }
        return try? JSONDecoder().decode(LeaderboardScore.self, from: data)
    }

    static func markSent(_ score: LeaderboardScore, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(score) { defaults.set(data, forKey: lastSentKey) }
    }
}

/// Сетевой клиент рейтинга. Обычный HTTPS без сторонних SDK.
struct LeaderboardClient {
    let baseURL: URL?
    var session: URLSession = .shared

    static var live: LeaderboardClient { LeaderboardClient(baseURL: LeaderboardConfig.baseURL()) }

    var isConfigured: Bool { baseURL != nil }

    func boardURL(scope: LeaderboardScope, period: LeaderboardPeriod, me: String?) -> URL? {
        guard let baseURL else { return nil }
        var parts = URLComponents(url: baseURL.appendingPathComponent("v1/leaderboard"), resolvingAgainstBaseURL: false)
        var items = [URLQueryItem(name: "period", value: period.rawValue)]
        if case .country(let code) = scope { items.append(URLQueryItem(name: "country", value: code.uppercased())) }
        if let me { items.append(URLQueryItem(name: "me", value: me)) }
        parts?.queryItems = items
        return parts?.url
    }

    func submitRequest(_ score: LeaderboardScore, secret: String) throws -> URLRequest {
        guard let baseURL else { throw LeaderboardError.notConfigured }
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/scores"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(score)
        request.timeoutInterval = 15
        return request
    }

    func deleteRequest(id: String, secret: String) throws -> URLRequest {
        guard let baseURL else { throw LeaderboardError.notConfigured }
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/players/\(id)"))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15
        return request
    }

    func fetch(scope: LeaderboardScope, period: LeaderboardPeriod, me: String?) async throws -> LeaderboardPage {
        guard let url = boardURL(scope: scope, period: period, me: me) else { throw LeaderboardError.notConfigured }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let data = try await send(request)
        guard let page = try? JSONDecoder().decode(LeaderboardPage.self, from: data) else { throw LeaderboardError.badResponse }
        return page
    }

    func submit(_ score: LeaderboardScore, secret: String) async throws {
        _ = try await send(try submitRequest(score, secret: secret))
    }

    func deletePlayer(id: String, secret: String) async throws {
        _ = try await send(try deleteRequest(id: id, secret: secret))
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LeaderboardError.network
        }
        guard let http = response as? HTTPURLResponse else { throw LeaderboardError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw LeaderboardError.server(http.statusCode) }
        return data
    }
}

/// Страны для выбора: сначала ближайшие, потом все по алфавиту.
enum CountryList {
    static let pinned = ["UZ", "KZ", "KG", "TJ", "TM", "RU", "BY", "UA", "AZ", "TR"]

    static func name(_ code: String, locale: Locale = Locale(identifier: "ru_RU")) -> String {
        locale.localizedString(forRegionCode: code) ?? code
    }

    /// Флаг из кода страны (региональные индикаторы Unicode).
    static func flag(_ code: String) -> String {
        let base: UInt32 = 0x1F1E6
        let letters = code.uppercased().unicodeScalars
        guard letters.count == 2, letters.allSatisfy({ ("A"..."Z").contains(Character($0)) }) else { return "🏳️" }
        return String(String.UnicodeScalarView(letters.compactMap { Unicode.Scalar(base + $0.value - 65) }))
    }

    /// Страна телефона, если её нет — Узбекистан.
    static func defaultCode(locale: Locale = .current) -> String {
        let code = locale.region?.identifier.uppercased() ?? ""
        return isoCodes().contains(code) ? code : "UZ"
    }

    /// Двухбуквенные коды стран (без континентов и числовых регионов).
    static func isoCodes() -> [String] {
        Locale.Region.isoRegions.map(\.identifier)
            .filter { $0.count == 2 && $0.allSatisfy { $0.isASCII && $0.isLetter } }
    }

    static func all() -> [String] {
        let rest = isoCodes()
            .filter { !pinned.contains($0) }
            .sorted { name($0).localizedCompare(name($1)) == .orderedAscending }
        return pinned + rest
    }
}

/// Отправка своего результата: только с согласия, только если сервер подключён и цифры изменились.
enum LeaderboardSync {
    static let minInterval: TimeInterval = 5 * 60
    static let lastSentAtKey = "leaderboard.lastSentAt"

    static func score(for hunter: HunterProfile, defaults: UserDefaults = .standard) -> LeaderboardScore? {
        guard let profile = CompetitorStore.load(defaults: defaults), profile.sharing else { return nil }
        let heroID = HeroAvatars.load(defaults: defaults)?.heroID ?? HeroAvatars.all[0].id
        return LeaderboardScore(profile: profile, hunter: hunter, heroID: heroID)
    }

    /// Нужно ли отправлять: результат изменился и с прошлой отправки прошло не меньше 5 минут (или force).
    static func shouldSend(_ score: LeaderboardScore, now: Date = .now, force: Bool = false,
                           defaults: UserDefaults = .standard) -> Bool {
        if force { return true }
        if CompetitorStore.lastSent(defaults: defaults) == score { return false }
        let last = defaults.double(forKey: lastSentAtKey)
        return last == 0 || now.timeIntervalSince1970 - last >= minInterval
    }

    @discardableResult
    static func syncIfNeeded(hunter: HunterProfile, client: LeaderboardClient = .live, force: Bool = false,
                             defaults: UserDefaults = .standard) async -> LeaderboardError? {
        guard client.isConfigured, let score = score(for: hunter, defaults: defaults),
              shouldSend(score, force: force, defaults: defaults) else { return nil }
        do {
            try await client.submit(score, secret: CompetitorStore.secret())
            CompetitorStore.markSent(score, defaults: defaults)
            defaults.set(Date.now.timeIntervalSince1970, forKey: lastSentAtKey)
            return nil
        } catch let error as LeaderboardError {
            return error
        } catch {
            return .network
        }
    }
}
