#if PROBE_SWIFTDATA
import SwiftUI
import SwiftData

// Минимальная проверка макросов SwiftData, которыми пользуется FitnessApp
// (@Model, @Attribute, @Relationship, @Query). Хранилище только в памяти:
// проба никогда не создаёт и не трогает файлы базы на устройстве.

@Model
final class ProbeItem {
    @Attribute(.unique) var key: String
    var createdAt: Date
    @Relationship(deleteRule: .cascade) var children: [ProbeChild] = []

    init(key: String, createdAt: Date = .now) {
        self.key = key
        self.createdAt = createdAt
    }
}

@Model
final class ProbeChild {
    var note: String
    init(note: String) { self.note = note }
}

struct SwiftDataProbeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ProbeItem.createdAt) private var items: [ProbeItem]

    var body: some View {
        Text("Записей в памяти: \(items.count)")
        Button("Добавить") {
            context.insert(ProbeItem(key: UUID().uuidString))
        }
    }
}
#endif
