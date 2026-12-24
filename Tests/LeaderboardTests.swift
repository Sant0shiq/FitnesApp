import XCTest
@testable import FitnessApp

final class LeaderboardTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "LeaderboardTests")
        defaults.removePersistentDomain(forName: "LeaderboardTests")
    }

    private func hunter(xp: Int = 1234, level: Int = 12, streak: Int = 4) -> HunterProfile {
        HunterProfile(totalXP: xp, level: level, rank: HunterRank.of(level: level), title: "Тест",
                      xpIntoLevel: 10, xpForLevel: 100, stats: HunterStats(), todayQuests: [], todayPaused: false,
                      questStreak: streak, bestQuestStreak: streak, shields: 0, events: [], achievements: [],
                      weekQuests: [], weekBoss: nil)
    }

    func testNicknameRules() {
        XCTAssertEqual(NicknameRule.normalize("  Кай   Охотник "), "Кай Охотник")
        XCTAssertNil(NicknameRule.problem("Kai_99"))
        XCTAssertNil(NicknameRule.problem("Алишер"))
        XCTAssertEqual(NicknameRule.problem("ab"), .tooShort)
        XCTAssertEqual(NicknameRule.problem(String(repeating: "a", count: 21)), .tooLong)
        XCTAssertEqual(NicknameRule.problem("<script>"), .badCharacters)
        XCTAssertEqual(NicknameRule.problem("kai@mail"), .badCharacters)
    }

    func testScoreContainsOnlyGameNumbers() throws {
        var profile = CompetitorProfile.new(nickname: " Kai ", countryCode: "uz")
        profile.sharing = true
        let score = LeaderboardScore(profile: profile, hunter: hunter(xp: -5), heroID: "hero2")
        XCTAssertEqual(score.nickname, "Kai")
        XCTAssertEqual(score.country, "UZ")
        XCTAssertEqual(score.totalXP, 0)
        XCTAssertEqual(score.rank, "D")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(score)) as? [String: Any]
        XCTAssertEqual(Set(json?.keys.map { $0 } ?? []),
                       ["id", "nickname", "country", "heroID", "level", "rank", "totalXP", "questStreak"])
    }

    func testNoScoreWithoutConsent() {
        CompetitorStore.save(CompetitorProfile.new(nickname: "Kai", countryCode: "UZ"), defaults: defaults)
        XCTAssertNil(LeaderboardSync.score(for: hunter(), defaults: defaults))
        var profile = CompetitorStore.load(defaults: defaults)!
        profile.sharing = true
        CompetitorStore.save(profile, defaults: defaults)
        XCTAssertNotNil(LeaderboardSync.score(for: hunter(), defaults: defaults))
    }

    func testShouldSendSkipsSameScoreAndThrottles() {
        var profile = CompetitorProfile.new(nickname: "Kai", countryCode: "UZ")
        profile.sharing = true
        let score = LeaderboardScore(profile: profile, hunter: hunter(), heroID: "hero1")
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(LeaderboardSync.shouldSend(score, now: now, defaults: defaults))
        CompetitorStore.markSent(score, defaults: defaults)
        defaults.set(now.timeIntervalSince1970, forKey: LeaderboardSync.lastSentAtKey)
        XCTAssertFalse(LeaderboardSync.shouldSend(score, now: now.addingTimeInterval(3600), defaults: defaults))
        let changed = LeaderboardScore(profile: profile, hunter: hunter(xp: 2000), heroID: "hero1")
        XCTAssertFalse(LeaderboardSync.shouldSend(changed, now: now.addingTimeInterval(60), defaults: defaults))
        XCTAssertTrue(LeaderboardSync.shouldSend(changed, now: now.addingTimeInterval(301), defaults: defaults))
        XCTAssertTrue(LeaderboardSync.shouldSend(score, now: now, force: true, defaults: defaults))
    }

    func testNotConfiguredDoesNothing() async {
        let client = LeaderboardClient(baseURL: nil)
        XCTAssertFalse(client.isConfigured)
        XCTAssertNil(client.boardURL(scope: .world, period: .week, me: nil))
        var profile = CompetitorProfile.new(nickname: "Kai", countryCode: "UZ")
        profile.sharing = true
        CompetitorStore.save(profile, defaults: defaults)
        let result = await LeaderboardSync.syncIfNeeded(hunter: hunter(), client: client, defaults: defaults)
        XCTAssertNil(result)
        XCTAssertNil(CompetitorStore.lastSent(defaults: defaults))
    }

    func testRequestShapes() throws {
        let client = LeaderboardClient(baseURL: URL(string: "https://example.workers.dev")!)
        let url = client.boardURL(scope: .country("uz"), period: .all, me: "abc")
        XCTAssertEqual(url?.absoluteString, "https://example.workers.dev/v1/leaderboard?period=all&country=UZ&me=abc")
        XCTAssertEqual(client.boardURL(scope: .world, period: .week, me: nil)?.absoluteString,
                       "https://example.workers.dev/v1/leaderboard?period=week")

        let profile = CompetitorProfile.new(nickname: "Kai", countryCode: "UZ")
        let score = LeaderboardScore(profile: profile, hunter: hunter(), heroID: "hero1")
        let put = try client.submitRequest(score, secret: "s3cret")
        XCTAssertEqual(put.httpMethod, "PUT")
        XCTAssertEqual(put.url?.path, "/v1/scores")
        XCTAssertEqual(put.value(forHTTPHeaderField: "Authorization"), "Bearer s3cret")
        let delete = try client.deleteRequest(id: profile.id, secret: "s3cret")
        XCTAssertEqual(delete.httpMethod, "DELETE")
        XCTAssertEqual(delete.url?.path, "/v1/players/\(profile.id)")
    }

    func testConfigURLRules() {
        XCTAssertNil(LeaderboardConfig.url(from: ""))
        XCTAssertNil(LeaderboardConfig.url(from: "http://insecure.example"))
        XCTAssertEqual(LeaderboardConfig.url(from: "https://a.workers.dev")?.host, "a.workers.dev")
        XCTAssertEqual(LeaderboardConfig.baseURL()?.host, "fitlevel.logiflow.uz")
    }

    func testDecodesServerPage() throws {
        let json = """
        {"entries":[{"place":1,"id":"a","nickname":"Kai","country":"UZ","heroID":"hero1","level":31,"rank":"B",
        "totalXP":52000,"weekXP":-40,"questStreak":9}],"me":null,"total":1}
        """
        let page = try JSONDecoder().decode(LeaderboardPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.entries.first?.hunterRank, .b)
        XCTAssertEqual(page.entries.first?.weekXP, -40)
        XCTAssertNil(page.me)
    }

    func testCountries() {
        XCTAssertEqual(CountryList.flag("UZ"), "🇺🇿")
        XCTAssertEqual(CountryList.flag("1"), "🏳️")
        let all = CountryList.all()
        XCTAssertEqual(all.first, "UZ")
        XCTAssertEqual(Set(all).count, all.count)
        XCTAssertTrue(all.contains("DE"))
        XCTAssertEqual(CountryList.defaultCode(locale: Locale(identifier: "ru")), "UZ")
        XCTAssertEqual(CountryList.defaultCode(locale: Locale(identifier: "ru_KZ")), "KZ")
    }
}
