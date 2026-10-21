import SwiftUI

/// Итоги дня: калории крупно + полоски белка, жиров и углеводов.
struct NutritionSummaryCard: View {
    let totals: NutritionValues
    let goals: Goals

    private var remaining: Double {
        Double(goals.calories) - totals.kcal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Калории", systemImage: "flame.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.calories)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Fmt.int(totals.kcal))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("/ \(Fmt.int(goals.calories)) ккал")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(remaining >= 0 ? "Осталось" : "Сверх цели")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(Fmt.int(abs(remaining)))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(remaining >= 0 ? Color.primary : Color.orange)
                }
            }

            ProgressBar(value: totals.kcal / Double(max(goals.calories, 1)), tint: Theme.calories)

            MacroRow(title: "Белок", current: totals.protein, goal: goals.protein, tint: Theme.protein)
            MacroRow(title: "Жиры", current: totals.fat, goal: goals.fat, tint: Theme.fat)
            MacroRow(title: "Углеводы", current: totals.carbs, goal: goals.carbs, tint: Theme.carbs)
        }
    }
}

/// Четыре числа в ряд: ккал · белки · жиры · углеводы.
struct NutritionValuesGrid: View {
    let values: NutritionValues

    var body: some View {
        HStack(spacing: 0) {
            cell(Fmt.int(values.kcal), "ккал", Theme.calories)
            cell(Fmt.compact(values.protein), "белки, г", Theme.protein)
            cell(Fmt.compact(values.fat), "жиры, г", Theme.fat)
            cell(Fmt.compact(values.carbs), "углеводы, г", Theme.carbs)
        }
    }

    private func cell(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    VStack(spacing: 24) {
        NutritionSummaryCard(
            totals: NutritionValues(kcal: 1850, protein: 142, fat: 54, carbs: 190),
            goals: Goals()
        )
        NutritionValuesGrid(values: NutritionValues(kcal: 220, protein: 46.2, fat: 2.4, carbs: 0))
    }
    .padding()
}
