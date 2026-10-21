import SwiftUI

/// Строка записи в дневнике: «Куриная грудка · 200 г · Б 46 · Ж 2 · У 0 · 220 ккал».
struct MealEntryRow: View {
    let entry: MealEntry

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name)
                    .font(.body)
                    .lineLimit(2)
                Text("\(Fmt.compact(entry.grams)) г · \(Fmt.macros(entry.nutrition))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            Text("\(Fmt.int(entry.kcal)) ккал")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .contentShape(Rectangle())
    }
}

/// Строка продукта в базе: название и КБЖУ на 100 г.
struct FoodRow: View {
    let food: Food

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(food.name)
                    .lineLimit(2)
                Text("на 100 г: \(Fmt.macros(food.per100g))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            Text("\(Fmt.int(food.kcalPer100g)) ккал")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
