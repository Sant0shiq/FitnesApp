import SwiftData

/// Список всех таблиц базы данных приложения.
/// Новую модель достаточно добавить сюда — и она начнёт сохраняться.
enum AppSchema {
    static var models: [any PersistentModel.Type] {
        [
            WeightEntry.self,
            WaistEntry.self,
            Food.self,
            Meal.self,
            MealIngredient.self,
            MealEntry.self,
            Workout.self,
            Exercise.self,
            WorkoutExercise.self,
            WorkoutSet.self,
            Supplement.self,
            SupplementIntake.self,
            WaterEntry.self,
            DailyActivity.self,
            ProgressPhoto.self,
            UserSettings.self
        ]
    }
}

/// Версия 1 — схема базы ровно в том виде, в каком она уже установлена у пользователей.
/// Модели этой версии НЕ менять: любое изменение хранимых полей — только новой версией
/// (SchemaV2 со своими копиями моделей) и этапом миграции в `AppMigrationPlan`, по согласованию с владельцем.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { AppSchema.models }
}

/// План миграций базы. Пока одна версия и ни одного этапа: данные не преобразуются.
enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
