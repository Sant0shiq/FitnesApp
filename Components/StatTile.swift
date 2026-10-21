import SwiftUI

/// Маленькая карточка показателя для сетки на главном экране.
struct StatTile: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    let systemImage: String
    var tint: Color = Theme.accent
    /// Прогресс 0…1 — если задан, рисуется полоска внизу.
    var progress: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if let progress {
                ProgressBar(value: progress, tint: tint)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .card()
    }
}

/// Тонкая полоска прогресса.
struct ProgressBar: View {
    let value: Double
    var tint: Color = Theme.accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule()
                    .fill(tint)
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 6)
    }
}

/// Строка «Белок 142 / 200 г» с полоской.
struct MacroRow: View {
    let title: String
    let current: Double
    let goal: Int
    var unit: String = "г"
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline)
                Spacer()
                Text("\(Fmt.int(current)) / \(Fmt.int(goal)) \(unit)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressBar(value: goal > 0 ? current / Double(goal) : 0, tint: tint)
        }
    }
}

#Preview {
    VStack {
        StatTile(title: "Шаги", value: "7 450", subtitle: "цель 8 000–10 000", systemImage: "figure.walk", tint: .mint, progress: 0.8)
        MacroRow(title: "Белок", current: 142, goal: 200, tint: .blue)
    }
    .padding()
}
