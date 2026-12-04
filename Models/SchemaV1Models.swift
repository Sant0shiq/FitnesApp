import Foundation
import SwiftData

// Замороженная копия схемы версии 1 — ровно та, что установлена у пользователя до SchemaV2.
// Нужна только для того, чтобы SwiftData узнала старую базу и перенесла её в версию 2.
// НЕ МЕНЯТЬ: любое изменение здесь ломает распознавание установленной базы.
// Только хранимые поля и связи, без вычисляемых свойств и логики.

extension SchemaV1 {
    @Model
    final class WeightEntry {
        var date: Date = Date.now
        var weight: Double = 0
        var note: String = ""
        var source: String = "manual"
        init(date: Date, weight: Double) { self.date = date; self.weight = weight }
    }

    @Model
    final class WaistEntry {
        var date: Date = Date.now
        var centimeters: Double = 0
        var note: String = ""
        var createdAt: Date = Date.now
        init(date: Date, centimeters: Double) { self.date = date; self.centimeters = centimeters }
    }

    @Model
    final class Food {
        var name: String = ""
        var category: String = ""
        var kcalPer100g: Double = 0
        var proteinPer100g: Double = 0
        var fatPer100g: Double = 0
        var carbsPer100g: Double = 0
        var gramsPerPiece: Double? = nil
        var isCustom: Bool = false
        var isFavorite: Bool = false
        var lastUsedAt: Date? = nil
        var lastGrams: Double? = nil
        @Relationship(deleteRule: .nullify, inverse: \MealIngredient.food)
        var mealIngredients: [MealIngredient] = []
        init(name: String, kcalPer100g: Double) { self.name = name; self.kcalPer100g = kcalPer100g }
    }

    @Model
    final class Meal {
        var name: String = ""
        var createdAt: Date = Date.now
        @Relationship(deleteRule: .cascade, inverse: \MealIngredient.meal)
        var ingredients: [MealIngredient] = []
        init(name: String) { self.name = name }
    }

    @Model
    final class MealIngredient {
        var grams: Double = 0
        var food: Food?
        var meal: Meal?
        var foodName: String = ""
        var kcalPer100g: Double = 0
        var proteinPer100g: Double = 0
        var fatPer100g: Double = 0
        var carbsPer100g: Double = 0
        init(grams: Double) { self.grams = grams }
    }

    @Model
    final class MealEntry {
        var date: Date = Date.now
        var mealTypeRaw: String = "breakfast"
        var name: String = ""
        var grams: Double = 0
        var kcal: Double = 0
        var protein: Double = 0
        var fat: Double = 0
        var carbs: Double = 0
        init(name: String, kcal: Double) { self.name = name; self.kcal = kcal }
    }

    @Model
    final class Workout {
        var date: Date = Date.now
        var templateCode: String = ""
        var title: String = ""
        var isFinished: Bool = false
        var notes: String = ""
        var finishedAt: Date? = nil
        @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
        var workoutExercises: [WorkoutExercise] = []
        init(templateCode: String, title: String) { self.templateCode = templateCode; self.title = title }
    }

    @Model
    final class Exercise {
        var key: String = ""
        var name: String = ""
        var muscleGroup: String = ""
        var unit: String = "кг"
        var note: String = ""
        @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise)
        var workoutExercises: [WorkoutExercise] = []
        init(key: String, name: String, muscleGroup: String) { self.key = key; self.name = name; self.muscleGroup = muscleGroup }
    }

    @Model
    final class WorkoutExercise {
        var position: Int = 0
        var targetSets: Int = 3
        var repMin: Int = 8
        var repMax: Int = 12
        var exerciseKey: String = ""
        var exerciseName: String = ""
        var muscleGroup: String = ""
        var unit: String = "кг"
        var exercise: Exercise?
        var workout: Workout?
        @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workoutExercise)
        var sets: [WorkoutSet] = []
        init(exerciseKey: String, position: Int) { self.exerciseKey = exerciseKey; self.position = position }
    }

    @Model
    final class WorkoutSet {
        var setNumber: Int = 1
        var weight: Double = 0
        var reps: Int = 0
        var rir: Int? = nil
        var isCompleted: Bool = false
        var completedAt: Date = Date.now
        var workoutExercise: WorkoutExercise?
        init(setNumber: Int, weight: Double, reps: Int) { self.setNumber = setNumber; self.weight = weight; self.reps = reps }
    }

    @Model
    final class Supplement {
        var key: String = ""
        var name: String = ""
        var dose: String = ""
        var unit: String = ""
        var timeOfDay: String = ""
        var isDaily: Bool = false
        var isActive: Bool = true
        var position: Int = 0
        var note: String = ""
        @Relationship(deleteRule: .nullify, inverse: \SupplementIntake.supplement)
        var intakes: [SupplementIntake] = []
        init(key: String, name: String) { self.key = key; self.name = name }
    }

    @Model
    final class SupplementIntake {
        var date: Date = Date.now
        var doseTaken: String = ""
        var unit: String = ""
        var supplementKey: String = ""
        var supplementName: String = ""
        var supplement: Supplement?
        init(supplementKey: String) { self.supplementKey = supplementKey }
    }

    @Model
    final class WaterEntry {
        var date: Date = Date.now
        var milliliters: Int = 0
        var createdAt: Date = Date.now
        init(milliliters: Int) { self.milliliters = milliliters }
    }

    @Model
    final class DailyActivity {
        var day: Date = Date.now
        var steps: Int = 0
        var activeKcal: Double = 0
        var cardioMinutes: Int = 0
        init(day: Date) { self.day = day }
    }

    @Model
    final class ProgressPhoto {
        var date: Date = Date.now
        var angleRaw: String = "front"
        var isBaseline: Bool = false
        @Attribute(.externalStorage) var imageData: Data = Data()
        init(imageData: Data) { self.imageData = imageData }
    }

    @Model
    final class UserSettings {
        var heightCm: Double = 190
        var age: Int = 31
        var startWeight: Double = 110
        var calorieGoal: Int = 2750
        var proteinGoal: Int = 200
        var fatGoal: Int = 80
        var carbsGoal: Int = 290
        var stepsGoalMin: Int = 8000
        var stepsGoalMax: Int = 10000
        var waterGoalMl: Int = 3000
        var paceMinKgPerWeek: Double = 0.4
        var paceMaxKgPerWeek: Double = 0.7
        init() {}
    }
}
