import Foundation
import SwiftData

/// Справочник добавок по умолчанию. Это только стартовые настройки:
/// дозу, единицу, название и активность можно изменить в «Настройках добавок».
enum SupplementSeeder {
    struct Item {
        let key: String
        let name: String
        let dose: String
        let unit: String
        let isDaily: Bool
        var note: String = ""
        /// Новые добавки из расширенного справочника приходят выключенными:
        /// включи нужные в «Настройках добавок», остальные не мешают в карточке «Сегодня».
        var isActive: Bool = true
    }

    static var items: [Item] {
        [
            Item(key: "creatine", name: "Креатин", dose: "5", unit: "г", isDaily: true, note: "Ежедневно"),
            Item(key: "protein", name: "Протеин", dose: "25", unit: "г", isDaily: false, note: "По необходимости, чтобы добрать белок"),
            Item(key: "omega3", name: "Омега-3", dose: "1", unit: "порция", isDaily: false),
            Item(key: "vitamin_d", name: "Витамин D", dose: "1", unit: "порция", isDaily: false),
            Item(key: "citrulline", name: "Цитруллин", dose: "6–8", unit: "г", isDaily: false),
            Item(key: "caffeine", name: "Кофеин", dose: "100–200", unit: "мг", isDaily: false)
        ] + catalog2026
    }

    /// Расширенный справочник (декабрь 2026). Дозы — типичные с упаковок, не назначение врача.
    static var catalog2026: [Item] {
        let off = false
        return [
            Item(key: "multivitamin", name: "Мультивитамины", dose: "1", unit: "таблетка", isDaily: true, isActive: off),
            Item(key: "magnesium", name: "Магний", dose: "200–400", unit: "мг", isDaily: true, note: "Вечером", isActive: off),
            Item(key: "zinc", name: "Цинк", dose: "15–25", unit: "мг", isDaily: true, isActive: off),
            Item(key: "vitamin_c", name: "Витамин C", dose: "500", unit: "мг", isDaily: false, isActive: off),
            Item(key: "vitamin_b", name: "Витамины группы B", dose: "1", unit: "капсула", isDaily: false, isActive: off),
            Item(key: "vitamin_k2", name: "Витамин K2", dose: "100", unit: "мкг", isDaily: false, note: "Часто вместе с D3", isActive: off),
            Item(key: "iron", name: "Железо", dose: "1", unit: "капсула", isDaily: false, note: "Только если анализы показали нехватку", isActive: off),
            Item(key: "calcium", name: "Кальций", dose: "500", unit: "мг", isDaily: false, isActive: off),
            Item(key: "iodine", name: "Йод", dose: "150", unit: "мкг", isDaily: false, isActive: off),
            Item(key: "folic_acid", name: "Фолиевая кислота", dose: "400", unit: "мкг", isDaily: false, isActive: off),
            Item(key: "bcaa", name: "BCAA", dose: "5–10", unit: "г", isDaily: false, note: "Вокруг тренировки", isActive: off),
            Item(key: "eaa", name: "EAA (незаменимые аминокислоты)", dose: "10", unit: "г", isDaily: false, isActive: off),
            Item(key: "glutamine", name: "Глютамин", dose: "5", unit: "г", isDaily: false, isActive: off),
            Item(key: "beta_alanine", name: "Бета-аланин", dose: "3–5", unit: "г", isDaily: false, isActive: off),
            Item(key: "arginine", name: "Аргинин", dose: "3–6", unit: "г", isDaily: false, isActive: off),
            Item(key: "taurine", name: "Таурин", dose: "1–2", unit: "г", isDaily: false, isActive: off),
            Item(key: "preworkout", name: "Предтренировочный комплекс", dose: "1", unit: "порция", isDaily: false, note: "За 20–30 минут до тренировки", isActive: off),
            Item(key: "casein", name: "Казеин", dose: "30", unit: "г", isDaily: false, note: "Перед сном", isActive: off),
            Item(key: "gainer", name: "Гейнер", dose: "100", unit: "г", isDaily: false, isActive: off),
            Item(key: "l_carnitine", name: "L-карнитин", dose: "1–2", unit: "г", isDaily: false, isActive: off),
            Item(key: "collagen", name: "Коллаген", dose: "10", unit: "г", isDaily: false, isActive: off),
            Item(key: "glucosamine", name: "Глюкозамин и хондроитин", dose: "1", unit: "порция", isDaily: false, note: "Для суставов", isActive: off),
            Item(key: "electrolytes", name: "Электролиты", dose: "1", unit: "порция", isDaily: false, note: "В жару и на длинных тренировках", isActive: off),
            Item(key: "melatonin", name: "Мелатонин", dose: "1–3", unit: "мг", isDaily: false, note: "За 30–60 минут до сна", isActive: off),
            Item(key: "ashwagandha", name: "Ашваганда", dose: "300–600", unit: "мг", isDaily: false, isActive: off),
            Item(key: "probiotic", name: "Пробиотик", dose: "1", unit: "капсула", isDaily: false, isActive: off),
            Item(key: "fiber", name: "Клетчатка (псиллиум)", dose: "5", unit: "г", isDaily: false, note: "Запивать водой", isActive: off),
            Item(key: "coenzyme_q10", name: "Коэнзим Q10", dose: "100", unit: "мг", isDaily: false, isActive: off),
            Item(key: "fish_oil_high", name: "Рыбий жир (высокая концентрация)", dose: "2", unit: "капсулы", isDaily: false, isActive: off),
            Item(key: "green_tea", name: "Экстракт зелёного чая", dose: "1", unit: "капсула", isDaily: false, isActive: off)
        ]
    }

    /// Добавляет недостающие добавки по ключу. Безопасно вызывать при каждом запуске:
    /// изменённые настройки не затираются, дублей не будет.
    static func seedIfNeeded(in context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Supplement>())) ?? []
        let existingKeys = Set(existing.map(\.key))
        let nextPosition = (existing.map(\.position).max() ?? -1) + 1

        var inserted = false
        for (offset, item) in items.enumerated() where !existingKeys.contains(item.key) {
            context.insert(Supplement(
                key: item.key,
                name: item.name,
                dose: item.dose,
                unit: item.unit,
                isDaily: item.isDaily,
                position: existing.isEmpty ? offset : nextPosition + offset,
                note: item.note
            ).activated(item.isActive))
            inserted = true
        }
        if inserted {
            saveSeed(context, reason: "seed supplements")
        }
    }
}

private extension Supplement {
    /// Задать «включена» при создании из справочника.
    func activated(_ value: Bool) -> Supplement {
        isActive = value
        return self
    }
}
