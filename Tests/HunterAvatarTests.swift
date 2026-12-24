import XCTest
@testable import FitnessApp

final class HunterAvatarTests: XCTestCase {
    func testSaveAndLoad() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "avatar-test-\(UUID().uuidString)"))
        XCTAssertNil(HunterAvatar.load(defaults: defaults))
        var style = AvatarStyle()
        style.build = .solid
        style.hair = .ponytail
        style.hairColor = 4
        HunterAvatar.save(style, defaults: defaults)
        XCTAssertEqual(HunterAvatar.load(defaults: defaults), style)
    }

    func testUnlocksGrowWithRank() {
        XCTAssertTrue(HunterAvatar.unlocks(for: .e).isEmpty)
        XCTAssertEqual(HunterAvatar.unlocks(for: .c), ["повязка", "куртка охотника"])
        XCTAssertEqual(HunterAvatar.unlocks(for: .s).count, 5)
        XCTAssertEqual(HunterAvatar.nextUnlock(after: .e)?.rank, .d)
        XCTAssertEqual(HunterAvatar.nextUnlock(after: .a)?.item, "золотая аура")
        XCTAssertNil(HunterAvatar.nextUnlock(after: .s))
    }

    func testPaletteIndexIsSafe() {
        XCTAssertEqual(HunterAvatar.index(7, count: 5), 2)
        XCTAssertEqual(HunterAvatar.index(-1, count: 5), 4)
        XCTAssertEqual(HunterAvatar.index(3, count: 0), 0)
    }

    func testBuildIsUsersChoiceAndOrdered() {
        XCTAssertEqual(AvatarStyle().build, .athletic, "по умолчанию — спортивное, не по весу")
        XCTAssertLessThan(AvatarStyle.Build.slim.waist, AvatarStyle.Build.solid.waist)
    }
}
