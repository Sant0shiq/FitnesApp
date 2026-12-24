import UIKit
import XCTest
@testable import FitnessApp

final class HeroAvatarsTests: XCTestCase {
    func testStagePerRank() {
        XCTAssertEqual(HunterRank.allCases.map(HeroAvatars.stage(for:)), [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(HeroAvatars.imageName(heroID: "hero2", rank: .s), "hero2_5")
        XCTAssertEqual(HeroAvatars.imageName(heroID: "unknown", rank: .e), "hero1_0")
        XCTAssertFalse(HeroAvatars.hasGlow(.c))
        XCTAssertTrue(HeroAvatars.hasGlow(.b))
    }

    func testEveryHeroHasAllStageImages() {
        for hero in HeroAvatars.all {
            for rank in HunterRank.allCases {
                let name = HeroAvatars.imageName(heroID: hero.id, rank: rank)
                XCTAssertNotNil(UIImage(named: name), name)
            }
        }
    }

    func testSaveLoadRoundTripAndUnknownHero() {
        let defaults = UserDefaults(suiteName: "hero-test-\(UUID().uuidString)")!
        XCTAssertNil(HeroAvatars.load(defaults: defaults))
        let choice = HeroChoice(heroID: "hero2", frameRaw: HeroFrame.glass.rawValue, glowRaw: HeroGlow.gold.rawValue)
        HeroAvatars.save(choice, defaults: defaults)
        XCTAssertEqual(HeroAvatars.load(defaults: defaults), choice)
        XCTAssertEqual(HeroAvatars.load(defaults: defaults)?.glow, .gold)

        HeroAvatars.save(HeroChoice(heroID: "gone"), defaults: defaults)
        XCTAssertNil(HeroAvatars.load(defaults: defaults))

        let broken = HeroChoice(heroID: "hero1", frameRaw: "x", glowRaw: "y")
        XCTAssertEqual(broken.frame, .rank)
        XCTAssertEqual(broken.glow, .blue)
    }
}
