import SwiftUI
import SwiftData

/// История воды по дням: сумма за каждый день и выполнение цели.
/// Нажатие на день открывает этот день, там можно удалить ошибочную запись.
struct WaterHistoryView: View {
    @Query(sort: \WaterEntry.date, order: .reverse) private var entries: [WaterEntry]
    @Query private var settings: [UserSettings]

    var body: some View {
        let goal = Goals(settings: settings.first).waterMl
        let days = WaterDaySummary.days(from: entries)

        Group {
            if days.isEmpty {
                ContentUnavailableView(
                    "Пока нет записей",
                    systemImage: "drop",
                    description: Text("Нажатия «+250», «+500», «+750» появятся здесь.")
                )
            } else {
                List {
                    Section {
                        ForEach(days) { summary in
                            NavigationLink {
                                WaterView(initialDay: summary.day)
                            } label: {
                                row(summary, goal: goal)
                            }
                        }
                    } footer: {
                        Text("Цель — текущая, \(Fmt.int(goal)) мл.")
                    }
                }
                .midnightList()
            }
        }
        .navigationTitle("История воды")
    }

    private func row(_ summary: WaterDaySummary, goal: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(DayRange.title(for: summary.day)), \(Fmt.shortDate(summary.day))")
                Spacer()
                Text("\(Fmt.int(summary.totalMl)) / \(Fmt.int(goal)) мл")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(summary.totalMl >= goal ? Theme.positive : .primary)
            }
            ProgressBar(value: goal > 0 ? Double(summary.totalMl) / Double(goal) : 0, tint: Theme.water)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        WaterHistoryView()
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
