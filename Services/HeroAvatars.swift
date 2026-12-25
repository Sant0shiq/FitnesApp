import Foundation

/// Нарисованный герой. У каждого 6 портретов — по одному на ранг E…S:
/// от подростка-новичка до героя со свечением.
struct Hero: Identifiable, Equatable {
    let id: String
    let name: String
    let detail: String
}

/// Рамка вокруг портрета.
enum HeroFrame: String, CaseIterable, Identifiable {
    case rank, glass, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rank: return "Цвет ранга"
        case .glass: return "Стекло"
        case .none: return "Без рамки"
        }
    }
}

/// Цвет свечения (появляется с ранга B).
enum HeroGlow: String, CaseIterable, Identifiable {
    case blue, violet, gold, crimson
    var id: String { rawValue }
    var title: String {
        switch self {
        case .blue: return "Синее"
        case .violet: return "Фиолетовое"
        case .gold: return "Золотое"
        case .crimson: return "Алое"
        }
    }
    var rgb: (Double, Double, Double) {
        switch self {
        case .blue: return (0.36, 0.62, 1.0)
        case .violet: return (0.71, 0.48, 1.0)
        case .gold: return (1.0, 0.80, 0.30)
        case .crimson: return (1.0, 0.33, 0.38)
        }
    }
}

/// Выбор игрока. Хранится в UserDefaults (база не меняется).
struct HeroChoice: Codable, Equatable {
    var heroID: String
    var frameRaw: String = HeroFrame.rank.rawValue
    var glowRaw: String = HeroGlow.blue.rawValue

    var frame: HeroFrame { HeroFrame(rawValue: frameRaw) ?? .rank }
    var glow: HeroGlow { HeroGlow(rawValue: glowRaw) ?? .blue }
}

enum HeroAvatars {
    static let storageKey = "hero.choice"

    static let all: [Hero] = [
        Hero(id: "hero1", name: "Кай", detail: "Чёрные волосы, синие глаза"),
        Hero(id: "hero2", name: "Рэн", detail: "Каштановые волосы, зелёные глаза"),
        Hero(id: "hero3", name: "Сора", detail: "Серебряные волосы, серо-голубые глаза"),
        Hero(id: "hero4", name: "Мира", detail: "Тёмный высокий хвост, карие глаза"),
        Hero(id: "hero5", name: "Юна", detail: "Розовое каре, фиолетовые глаза"),
        Hero(id: "hero6", name: "Айла", detail: "Рыжие волнистые волосы, зелёные глаза"),
    ]

    static func hero(_ id: String) -> Hero { all.first { $0.id == id } ?? all[0] }

    /// Стадия портрета по рангу: E — 0 … S — 5.
    static func stage(for rank: HunterRank) -> Int {
        HunterRank.allCases.firstIndex(of: rank) ?? 0
    }

    static func imageName(heroID: String, rank: HunterRank) -> String {
        "\(hero(heroID).id)_\(stage(for: rank))"
    }

    /// Свечение вокруг портрета — награда с ранга B.
    static func hasGlow(_ rank: HunterRank) -> Bool { rank >= .b }

    static func load(defaults: UserDefaults = .standard) -> HeroChoice? {
        guard let data = defaults.data(forKey: storageKey),
              let choice = try? JSONDecoder().decode(HeroChoice.self, from: data) else { return nil }
        return all.contains { $0.id == choice.heroID } ? choice : nil
    }

    static func save(_ choice: HeroChoice, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(choice) { defaults.set(data, forKey: storageKey) }
    }
}
