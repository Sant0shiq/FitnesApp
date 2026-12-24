import SwiftData

/// Список всех таблиц базы данных приложения в текущей версии схемы (SchemaV4).
/// Новую хранимую модель или поле добавлять только новой версией схемы и этапом в `AppMigrationPlan`.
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
            UserSettings.self,
            WorkoutPlan.self,
            WorkoutPlanExercise.self,
            PantryItem.self,
            ShoppingItem.self,
            SleepEntry.self,
            MoodCheckIn.self,
            TrainingLimitation.self
        ]
    }

    /// Текущая версия схемы.
    typealias Current = SchemaV4
}

/// Версия 1 — схема, установленная у пользователя до декабря 2026.
/// Её модели заморожены в `SchemaV1Models.swift` и не меняются.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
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

/// Версия 2 — только добавления, ничего не удаляется и не переименовывается:
/// - новые модели `WorkoutPlan` и `WorkoutPlanExercise` (свои программы тренировок);
/// - `Food.barcode: String?` (штрихкод, по умолчанию nil);
/// - `Exercise.equipment: String` (оборудование, по умолчанию "");
/// - `UserSettings.sexRaw`, `activityLevelRaw`, `goalRaw: String` (анкета для нормы КБЖУ, по умолчанию "").
/// RPE отдельно не хранится: у подхода уже есть `rir`, RPE = 10 − RIR.
enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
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
            UserSettings.self,
            WorkoutPlan.self,
            WorkoutPlanExercise.self
        ]
    }
}

/// Версия 3 — только добавления: новые модели `PantryItem` («Дома есть») и `ShoppingItem`
/// (список покупок). Существующие модели и поля не меняются, поэтому V2 ссылается на те же классы.
/// Список задан явно: с версии 4 `AppSchema.models` длиннее, а состав V3 меняться не должен.
enum SchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }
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
            UserSettings.self,
            WorkoutPlan.self,
            WorkoutPlanExercise.self,
            PantryItem.self,
            ShoppingItem.self
        ]
    }
}

/// Версия 4 — только добавления (согласовано владельцем 2026-12-24): `SleepEntry` (сон),
/// `MoodCheckIn` (самочувствие) и `TrainingLimitation` (ограничения для тренировок).
/// Существующие модели и поля не меняются. План и откат: `docs/MIGRATION_SCHEMA_V4.md`.
enum SchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }
    static var models: [any PersistentModel.Type] { AppSchema.models }
}

/// План миграций базы.
/// V1 → V2 → V3 → V4. V1 → V2 — лёгкая миграция: SwiftData добавляет пустые таблицы и столбцы со значениями по умолчанию,
/// существующие записи не преобразуются и не удаляются. Перед первым открытием в версии 2
/// делается внеочередная резервная копия (`AppDatabase.open`).
enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self] }
    static var stages: [MigrationStage] { [v1ToV2, v2ToV3, v3ToV4] }

    static let v1ToV2 = MigrationStage.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)
    /// V2 → V3 — лёгкая миграция: добавляются две пустые таблицы, записи не меняются.
    static let v2ToV3 = MigrationStage.lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self)
    /// V3 → V4 — лёгкая миграция: добавляются три пустые таблицы, записи не меняются.
    static let v3ToV4 = MigrationStage.lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self)
}
