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
                for hair in hero.hairStyles.indices {
                    let name = HeroAvatars.imageName(heroID: hero.id, rank: rank, hair: hair)
                    XCTAssertNotNil(UIImage(named: name), name)
                }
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

    func testHairNamesAndOldSavesWithoutHair() throws {
        let hero = HeroAvatars.all[0]
        XCTAssertEqual(HeroAvatars.imageName(heroID: hero.id, rank: .e, hair: 0), "\(hero.id)_0")
        if hero.hairStyles.count > 1 {
            XCTAssertEqual(HeroAvatars.imageName(heroID: hero.id, rank: .s, hair: 1), "\(hero.id)_h1_5")
        }
        // Неизвестный номер причёски — исходный портрет.
        XCTAssertEqual(HeroAvatars.imageName(heroID: hero.id, rank: .e, hair: 99), "\(hero.id)_0")

        // Сохранение из прошлой версии (без поля hair) читается.
        let old = #"{"heroID":"hero2","frameRaw":"glass","glowRaw":"gold"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(HeroChoice.self, from: old)
        XCTAssertEqual(decoded.heroID, "hero2")
        XCTAssertEqual(decoded.hair, 0)
        XCTAssertEqual(decoded.glow, .gold)

        let defaults = UserDefaults(suiteName: "hero-hair-\(UUID().uuidString)")!
        HeroAvatars.save(HeroChoice(heroID: "hero1", hair: 2), defaults: defaults)
        XCTAssertEqual(HeroAvatars.load(defaults: defaults)?.hair, 2)
    }
}
