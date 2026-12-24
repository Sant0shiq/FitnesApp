import Foundation

/// Группы справочника добавок и подсказки «что ещё может пригодиться под твою цель».
/// Это справка, а не назначение: подсказки только предлагают добавить добавку в свой список,
/// сами ничего не включают и не меняют дозы.
enum SupplementCatalog {
    enum Category: String, CaseIterable, Identifiable {
        case sport, protein, vitamins, sleep, joints, health, custom
        var id: String { rawValue }

        var title: String {
            switch self {
            case .sport: return "Спорт и тренировки"
            case .protein: return "Белок и калории"
            case .vitamins: return "Витамины и минералы"
            case .sleep: return "Сон и стресс"
            case .joints: return "Суставы и связки"
            case .health: return "Общее здоровье"
            case .custom: return "Свои добавки"
            }
        }
    }

    /// Ключ добавки, созданной пользователем.
    static let customKeyPrefix = "custom_"

    static func isCustom(_ key: String) -> Bool { key.hasPrefix(customKeyPrefix) }

    private static let categoryByKey: [String: Category] = {
        var map: [String: Category] = [:]
        let groups: [(Category, [String])] = [
            (.sport, ["creatine", "creatine_hcl", "citrulline", "citrulline_malate", "caffeine", "beta_alanine",
                      "arginine", "taurine", "preworkout", "bcaa", "eaa", "glutamine", "leucine", "hmb",
                      "betaine", "electrolytes", "isotonic", "carbs_drink", "l_carnitine", "tyrosine", "cla"]),
            (.protein, ["protein", "whey_isolate", "casein", "plant_protein", "egg_protein", "beef_protein",
                        "protein_bar", "gainer"]),
            (.vitamins, ["multivitamin", "vitamin_d", "vitamin_d_k2", "vitamin_k2", "vitamin_c", "vitamin_b",
                         "vitamin_b12", "vitamin_a", "vitamin_e", "biotin", "folic_acid", "magnesium", "zinc",
                         "zma", "iron", "calcium", "iodine", "selenium", "chromium", "potassium"]),
            (.sleep, ["melatonin", "glycine", "theanine", "ashwagandha", "rhodiola", "ginseng", "five_htp"]),
            (.joints, ["collagen", "glucosamine", "msm", "hyaluronic"]),
            (.health, ["omega3", "omega_369", "fish_oil_high", "probiotic", "fiber", "coenzyme_q10", "green_tea",
                       "nac", "ala", "curcumin", "lecithin", "spirulina", "chlorella", "tribulus"])
        ]
        for (category, keys) in groups {
            for key in keys { map[key] = category }
        }
        return map
    }()

    static func category(forKey key: String) -> Category {
        if isCustom(key) { return .custom }
        return categoryByKey[key] ?? .health
    }

    /// Подсказка: ключ добавки из справочника и короткое «зачем».
    struct Recommendation: Equatable, Identifiable {
        let key: String
        let reason: String
        var id: String { key }
    }

    /// Порядок важен: сначала то, что лучше всего изучено для этой цели.
    static func recommendations(for goal: BodyGoal?) -> [Recommendation] {
        switch goal {
        case .lose:
            return [
                Recommendation(key: "protein", reason: "Проще добрать белок на дефиците и сохранить мышцы"),
                Recommendation(key: "creatine", reason: "Помогает держать силу в зале, пока калорий меньше"),
                Recommendation(key: "fiber", reason: "Дольше держит сытость"),
                Recommendation(key: "caffeine", reason: "Бодрость на тренировке, когда еды меньше обычного"),
                Recommendation(key: "multivitamin", reason: "Подстраховка, если рацион сильно урезан"),
                Recommendation(key: "electrolytes", reason: "Если много потеешь или пьёшь много воды")
            ]
        case .gain:
            return [
                Recommendation(key: "creatine", reason: "Самая изученная добавка для силы и массы"),
                Recommendation(key: "protein", reason: "Добрать белок, если не хватает из еды"),
                Recommendation(key: "gainer", reason: "Если трудно съесть норму калорий"),
                Recommendation(key: "casein", reason: "Медленный белок на ночь"),
                Recommendation(key: "beta_alanine", reason: "Больше повторений в подходах на 8–15 раз"),
                Recommendation(key: "citrulline", reason: "Пампинг и выносливость на тренировке")
            ]
        case .maintain:
            return [
                Recommendation(key: "creatine", reason: "Сила и восстановление при регулярных тренировках"),
                Recommendation(key: "omega3", reason: "Если рыбу ешь реже двух раз в неделю"),
                Recommendation(key: "vitamin_d", reason: "Если мало солнца; уровень лучше проверить анализом"),
                Recommendation(key: "magnesium", reason: "Часто берут для сна и восстановления"),
                Recommendation(key: "protein", reason: "Если белка из еды не хватает")
            ]
        case nil:
            return [
                Recommendation(key: "creatine", reason: "Самая изученная добавка для тренировок"),
                Recommendation(key: "protein", reason: "Удобно добрать белок"),
                Recommendation(key: "vitamin_d", reason: "Если мало солнца; уровень лучше проверить анализом"),
                Recommendation(key: "omega3", reason: "Если рыбу ешь редко")
            ]
        }
    }

    /// Подсказка, готовая к показу: добавка из базы и «зачем».
    struct Suggestion: Identifiable {
        let supplement: Supplement
        let reason: String
        var id: String { supplement.key }
    }

    /// Подсказки без того, что уже есть в «Моих добавках». Ключи, которых нет в базе, пропускаются.
    static func suggestions(for goal: BodyGoal?, supplements: [Supplement], limit: Int = .max) -> [Suggestion] {
        let byKey = Dictionary(supplements.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let items = recommendations(for: goal).compactMap { rec -> Suggestion? in
            guard let supplement = byKey[rec.key], !supplement.isActive else { return nil }
            return Suggestion(supplement: supplement, reason: rec.reason)
        }
        return Array(items.prefix(max(0, limit)))
    }

    static let disclaimer = "Подсказки — общая справка, не назначение. При хронических болезнях, беременности или приёме лекарств сначала спроси врача."
}
