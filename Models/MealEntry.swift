import Foundation
import SwiftData

/// Приём пищи. Порядок вариантов = порядок на экране «Питание».
/// В базе хранится rawValue ("breakfast" и т.д.), поэтому порядок можно менять безопасно.
enum MealType: String, CaseIterable, Identifiable {
    case breakfast
    case lunch
    case dinner
    case snack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "Завтрак"
        case .lunch: return "Обед"
        case .dinner: return "Ужин"
        case .snack: return "Перекус"
        }
    }

    var systemImage: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "carrot.fill"
        }
    }

    /// Приём пищи, который логично предложить по текущему времени.
    static func suggested(for date: Date = .now) -> MealType {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 4..<11: return .breakfast
        case 11..<16: return .lunch
        case 16..<18: return .snack
        default: return .dinner
        }
    }
}

/// Запись в дневнике питания: что съедено, сколько и в какой приём пищи.
/// Калории и БЖУ сохраняются прямо в записи, чтобы история не менялась,
/// если позже отредактировать продукт в базе.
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

    init(date: Date = .now, mealType: MealType, name: String, grams: Double, nutrition: NutritionValues) {
        self.date = date
        self.mealTypeRaw = mealType.rawValue
        self.name = name
        self.grams = grams
        self.kcal = nutrition.kcal
        self.protein = nutrition.protein
        self.fat = nutrition.fat
        self.carbs = nutrition.carbs
    }

    var mealType: MealType {
        get { MealType(rawValue: mealTypeRaw) ?? .breakfast }
        set { mealTypeRaw = newValue.rawValue }
    }

    var nutrition: NutritionValues {
        NutritionValues(kcal: kcal, protein: protein, fat: fat, carbs: carbs)
    }
}
