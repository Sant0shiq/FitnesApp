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
