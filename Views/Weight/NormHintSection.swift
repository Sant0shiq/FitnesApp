import SwiftUI
import SwiftData

/// Подсказка «поправить норму калорий» на экране «Вес».
/// Норма меняется только после подтверждения; записи дневника не трогаются.
struct NormHintSection: View {
    let daily: [DailyWeight]
    let settings: UserSettings?

    @Environment(\.modelContext) private var context
    @Query private var meals: [MealEntry]
    @AppStorage("normHint.snoozedUntil") private var snoozedUntil: Double = 0
    @State private var confirming = false

    init(daily: [DailyWeight], settings: UserSettings?, now: Date = .now) {
        self.daily = daily
        self.settings = settings
        let start = Calendar.current.date(byAdding: .day, value: -15, to: Calendar.current.startOfDay(for: now)) ?? now
        _meals = Query(filter: #Predicate<MealEntry> { $0.date >= start })
    }

    var body: some View {
        if let suggestion, Date.now.timeIntervalSince1970 >= snoozedUntil {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label(suggestion.title, systemImage: "slider.horizontal.3")
                        .font(.headline)
                    Text(suggestion.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Применить") { confirming = true }
                            .buttonStyle(.formaPrimary)
                        Button("Не сейчас") { snooze() }
                            .buttonStyle(.bordered)
                    }
                    .padding(.top, 4)
                }
                .padding(.vertical, 6)
            } header: {
                Text("Норма калорий")
            }
            .confirmationDialog(
                "Изменить норму на \(suggestion.suggested.calories) ккал?",
                isPresented: $confirming,
                titleVisibility: .visible
            ) {
                Button("Изменить норму") { apply(suggestion) }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Сейчас \(suggestion.current.calories) ккал. Записи дневника не изменятся, норму можно вернуть в настройках.")
            }
        }
    }

    private var suggestion: NormSuggestion? {
        let goals = Goals(settings: settings)
        return NormAdjustmentAdvisor.suggestion(
            daily: daily,
            meals: meals.map { (date: $0.date, kcal: $0.kcal) },
            goals: NutritionGoalsService.current(from: settings),
            bodyGoal: settings.flatMap { BodyGoal(rawValue: $0.goalRaw) },
            paceMin: goals.paceMin,
            paceMax: goals.paceMax
        )
    }

    private func apply(_ suggestion: NormSuggestion) {
        if NutritionGoalsService.save(suggestion.suggested, in: context) {
            snooze()
        }
    }

    private func snooze() {
        let until = Calendar.current.date(byAdding: .day, value: NormAdjustmentAdvisor.snoozeDays, to: .now) ?? .now
        snoozedUntil = until.timeIntervalSince1970
    }
}
