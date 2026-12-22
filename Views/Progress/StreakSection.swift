import SwiftUI

/// Серия дней с записями и календарь текущего месяца.
struct StreakSection: View {
    let days: Set<Date>
    var today: Date = .now

    private let weekdays = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    var body: some View {
        let current = ProgressStreak.current(days: days, today: today)
        let best = ProgressStreak.best(days: days)
        let todayStart = Calendar.current.startOfDay(for: today)

        Section {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "flame.fill")
                    .font(.title2)
                    .foregroundStyle(current > 0 ? Theme.calories : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(current > 0 ? ProgressStreak.daysText(current) + " подряд" : "Серии пока нет")
                        .font(.title2.weight(.bold))
                    Text(subtitle(current: current, best: best, todayLogged: days.contains(todayStart)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)

            VStack(spacing: 6) {
                HStack {
                    ForEach(weekdays, id: \.self) { name in
                        Text(name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(Array(ProgressStreak.monthGrid(containing: today).enumerated()), id: \.offset) { _, week in
                    HStack {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                            dayCell(day, today: todayStart)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            .accessibilityLabel("Календарь месяца: отмечены дни с записями")
        } header: {
            Text("Серия · \(Fmt.monthYear(today))")
        } footer: {
            Text("День засчитывается, если в нём есть любая запись: еда, тренировка, вес или вода.")
        }
    }

    private func subtitle(current: Int, best: Int, todayLogged: Bool) -> String {
        var parts: [String] = []
        if current > 0 && !todayLogged { parts.append("запиши что-нибудь сегодня, чтобы не прервать") }
        if best > 0 { parts.append("рекорд: \(ProgressStreak.daysText(best))") }
        if parts.isEmpty { return "Сделай запись сегодня — начнётся серия." }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func dayCell(_ day: Date?, today: Date) -> some View {
        if let day {
            let active = days.contains(day)
            let isToday = day == today
            Text("\(Calendar.current.component(.day, from: day))")
                .font(.caption.weight(isToday ? .bold : .regular).monospacedDigit())
                .frame(width: 30, height: 30)
                .background {
                    if active {
                        Circle().fill(Theme.calories.opacity(0.85))
                    }
                }
                .overlay {
                    if isToday {
                        Circle().stroke(Theme.accent, lineWidth: 1.5)
                    }
                }
                .foregroundStyle(active ? Color.black : (day > today ? Color.secondary.opacity(0.5) : Color.primary))
        } else {
            Color.clear.frame(width: 30, height: 30)
        }
    }
}
