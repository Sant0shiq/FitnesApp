import Foundation

/// Внешность аватара «Системы». Хранится в UserDefaults (JSON), база не меняется.
/// Телосложение выбирает сам пользователь: приложение не подбирает его по весу.
struct AvatarStyle: Codable, Equatable {
    enum Build: String, Codable, CaseIterable, Identifiable {
        case slim, athletic, strong, solid
        var id: String { rawValue }
        var title: String {
            switch self {
            case .slim: return "Стройное"
            case .athletic: return "Спортивное"
            case .strong: return "Мощное"
            case .solid: return "Крупное"
            }
        }
        /// Ширина плеч и талии относительно размера аватара.
        var shoulders: Double {
            switch self {
            case .slim: return 0.46
            case .athletic: return 0.56
            case .strong: return 0.64
            case .solid: return 0.62
            }
        }
        var waist: Double {
            switch self {
            case .slim: return 0.34
            case .athletic: return 0.38
            case .strong: return 0.44
            case .solid: return 0.56
            }
        }
    }

    enum Hair: String, Codable, CaseIterable, Identifiable {
        case spiky, short, long, ponytail, buzz
        var id: String { rawValue }
        var title: String {
            switch self {
            case .spiky: return "Ёжик"
            case .short: return "Короткие"
            case .long: return "Длинные"
            case .ponytail: return "Хвост"
            case .buzz: return "Под ноль"
            }
        }
    }

    var build: Build = .athletic
    var hair: Hair = .spiky
    var skin: Int = 1
    var hairColor: Int = 0
    var eyeColor: Int = 0
    var outfit: Int = 0

    static let skinTones: [(Double, Double, Double)] = [
        (1.0, 0.89, 0.80), (0.96, 0.80, 0.66), (0.85, 0.66, 0.50), (0.64, 0.46, 0.33), (0.42, 0.29, 0.21)
    ]
    static let hairColors: [(Double, Double, Double)] = [
        (0.10, 0.10, 0.14), (0.36, 0.22, 0.13), (0.86, 0.72, 0.42), (0.92, 0.93, 0.97), (0.36, 0.55, 1.0), (0.85, 0.25, 0.30)
    ]
    static let eyeColors: [(Double, Double, Double)] = [
        (0.36, 0.62, 1.0), (0.45, 0.30, 0.18), (0.30, 0.70, 0.45), (0.65, 0.35, 0.90), (0.95, 0.70, 0.20)
    ]
    static let outfits: [(Double, Double, Double)] = [
        (0.12, 0.15, 0.25), (0.20, 0.20, 0.22), (0.45, 0.12, 0.16), (0.10, 0.30, 0.35), (0.85, 0.86, 0.90)
    ]
}

enum HunterAvatar {
    static let storageKey = "hunter.avatar"

    static func load(defaults: UserDefaults = .standard) -> AvatarStyle? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(AvatarStyle.self, from: data)
    }

    static func save(_ style: AvatarStyle, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(style) {
            defaults.set(data, forKey: storageKey)
        }
    }

    /// Что открывается на ранге: так аватар растёт вместе с охотником.
    static func unlocks(for rank: HunterRank) -> [String] {
        var items: [String] = []
        if rank >= .d { items.append("повязка") }
        if rank >= .c { items.append("куртка охотника") }
        if rank >= .b { items.append("наплечники") }
        if rank >= .a { items.append("плащ") }
        if rank >= .s { items.append("золотая аура") }
        return items
    }

    static func nextUnlock(after rank: HunterRank) -> (rank: HunterRank, item: String)? {
        let order: [(HunterRank, String)] = [(.d, "повязка"), (.c, "куртка охотника"), (.b, "наплечники"), (.a, "плащ"), (.s, "золотая аура")]
        return order.first { $0.0 > rank }.map { (rank: $0.0, item: $0.1) }
    }

    /// Безопасный индекс палитры.
    static func index(_ value: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((value % count) + count) % count
    }
}
