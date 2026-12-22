import Foundation
import SwiftData

/// Заполняет справочник упражнений. Безопасно вызывать при каждом запуске:
/// добавляются только упражнения с новыми ключами, переименованные не затираются.
enum ExerciseSeeder {
    static func seedIfNeeded(in context: ModelContext) {
        if (try? insertMissing(in: context)) == true {
            saveSeed(context, reason: "seed exercises")
        }
    }

    /// Добавляет в контекст недостающие упражнения, НЕ сохраняя их: сохраняет вызывающий
    /// (например, вместе с новой тренировкой одним сохранением). Возвращает, было ли что-то добавлено.
    /// Если справочник не удалось прочитать, бросает ошибку и ничего не добавляет (без дублей).
    @discardableResult
    static func insertMissing(in context: ModelContext) throws -> Bool {
        let existing = try context.fetch(FetchDescriptor<Exercise>())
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
        return inserted
    }
}
