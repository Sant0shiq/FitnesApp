import SwiftUI

/// Расчёт сегментов кольца дня: доля калорий из белков, жиров и углеводов от цели.
enum DayRingMath {
    /// Доли кольца (0…1) для белков, жиров и углеводов по 4/9/4 ккал на грамм.
    /// Если съедено больше цели, доли сжимаются пропорционально, чтобы кольцо было ровно полным.
    static func fractions(protein: Double, fat: Double, carbs: Double, goalKcal: Int) -> [Double] {
        let parts = [max(protein, 0) * 4, max(fat, 0) * 9, max(carbs, 0) * 4]
        let total = parts.reduce(0, +)
        guard total > 0 else { return [0, 0, 0] }
        let base = max(Double(goalKcal), total)
        return parts.map { $0 / base }
    }

    /// Сколько ккал осталось до цели. Отрицательное значение — перебор.
    static func remaining(eatenKcal: Double, goalKcal: Int) -> Int {
        Int((Double(goalKcal) - eatenKcal).rounded())
    }
}

/// Кольцо дня: три сегмента (белки, жиры, углеводы) и остаток калорий в центре.
struct DayRing: View {
    let protein: Double
    let fat: Double
    let carbs: Double
    let eatenKcal: Double
    let goalKcal: Int
    var size: CGFloat = 140
    var lineWidth: CGFloat = 12

    private var segments: [(start: Double, end: Double, color: Color)] {
        let f = DayRingMath.fractions(protein: protein, fat: fat, carbs: carbs, goalKcal: goalKcal)
        let colors = [Theme.protein, Theme.fat, Theme.carbs]
        var start = 0.0
        var result: [(start: Double, end: Double, color: Color)] = []
        for (i, part) in f.enumerated() where part > 0 {
            // Небольшой зазор между сегментами, если сегмент достаточно длинный.
            let gap = part > 0.02 ? 0.006 : 0
            result.append((start: start, end: start + part - gap, color: colors[i]))
            start += part
        }
        return result
    }

    var body: some View {
        let remaining = DayRingMath.remaining(eatenKcal: eatenKcal, goalKcal: goalKcal)
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                Circle()
                    .trim(from: seg.start, to: seg.end)
                    .stroke(seg.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text(Fmt.int(Double(abs(remaining))))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(remaining >= 0 ? "ккал осталось" : "ккал сверх цели")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(lineWidth + 4)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText(remaining)))
    }
}

extension DayRing {
    fileprivate func accessibilityText(_ remaining: Int) -> String {
        remaining >= 0 ? "Осталось \(remaining) килокалорий" : "Сверх цели \(-remaining) килокалорий"
    }
}

#Preview {
    DayRing(protein: 96, fat: 48, carbs: 150, eatenKcal: 1420, goalKcal: 2300)
        .padding()
        .background(MidnightBackground())
}
