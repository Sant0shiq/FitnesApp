import Foundation
import SwiftData

/// Заполняет справочник упражнений. Безопасно вызывать при каждом запуске:
/// добавляются только упражнения с новыми ключами, переименованные не затираются.
enum ExerciseSeeder {
    static func seedIfNeeded(in context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let existingKeys = Set(existing.map(\.key))

        var inserted = false
        for definition in WorkoutPrograms.catalog where !existingKeys.contains(definition.key) {
            context.insert(Exercise(
                key: definition.key,
                name: definition.name,
                muscleGroup: definition.muscleGroup,
                unit: definition.unit
            ))
            inserted = true
        }
        if inserted {
            try? context.save()
        }
    }
}
