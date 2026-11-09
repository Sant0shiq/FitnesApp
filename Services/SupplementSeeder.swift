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
    }

    static var items: [Item] {
        [
            Item(key: "creatine", name: "Креатин", dose: "5", unit: "г", isDaily: true, note: "Ежедневно"),
            Item(key: "protein", name: "Протеин", dose: "25", unit: "г", isDaily: false, note: "По необходимости, чтобы добрать белок"),
            Item(key: "omega3", name: "Омега-3", dose: "1", unit: "порция", isDaily: false),
            Item(key: "vitamin_d", name: "Витамин D", dose: "1", unit: "порция", isDaily: false),
            Item(key: "citrulline", name: "Цитруллин", dose: "6–8", unit: "г", isDaily: false),
            Item(key: "caffeine", name: "Кофеин", dose: "100–200", unit: "мг", isDaily: false)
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
            ))
            inserted = true
        }
        if inserted {
            saveSeed(context, reason: "seed supplements")
        }
    }
}
