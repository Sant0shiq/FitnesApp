import SwiftUI
import SwiftData

/// «Настройки». Пока здесь только цели; остальные настройки появятся позже.
struct SettingsView: View {
    @Query private var settings: [UserSettings]
    @AppStorage(HomeAIConfig.urlKey) private var homeAIURL = ""
    @AppStorage(HealthSync.enabledKey) private var healthEnabled = false
    @AppStorage(WeightReminder.enabledKey) private var weightReminderEnabled = false
    @AppStorage(DailyReminders.waterEnabledKey) private var waterReminderEnabled = false
    @AppStorage(DailyReminders.diaryEnabledKey) private var diaryReminderEnabled = false

    @AppStorage(ProteinReminder.enabledKey) private var proteinReminderEnabled = false

    private var dailyRemindersText: String {
        var parts: [String] = []
        if waterReminderEnabled { parts.append("вода") }
        if diaryReminderEnabled { parts.append("запись еды") }
        if proteinReminderEnabled { parts.append("белок") }
        guard !parts.isEmpty else { return "Выключено" }
        return parts.joined(separator: ", ").prefix(1).uppercased() + parts.joined(separator: ", ").dropFirst()
    }
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.dark.rawValue

    var body: some View {
        let goals = NutritionGoalsService.current(from: settings.first)

        List {
            Section {
                Picker("Тема", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { item in
                        Text(item.title).tag(item.rawValue)
                    }
                }
                .accessibilityIdentifier("appearance-picker")
            } header: {
                Text("Оформление")
            } footer: {
                Text("Если тема сменилась не везде, закрой и открой приложение.")
            }

            Section("Цели") {
                NavigationLink {
                    NormQuestionnaireView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Анкета и норма")
                        Text(BodyGoal(rawValue: settings.first?.goalRaw ?? "")?.title ?? "Цель, рост, вес, активность → норма КБЖУ")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("norm-questionnaire")
                NavigationLink {
                    NutritionGoalsView(current: goals)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Цели питания")
                        Text("\(Fmt.int(goals.calories)) ккал · Б \(goals.protein) · Ж \(goals.fat) · У \(goals.carbs)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("nutrition-goals")
            }

            Section("Напоминания") {
                NavigationLink {
                    WeightReminderView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Напоминание о весе")
                        Text(weightReminderEnabled ? "Раз в неделю" : "Выключено")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("weight-reminder")
                NavigationLink {
                    DailyRemindersView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Вода, дневник, белок")
                        Text(dailyRemindersText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("daily-reminders")
            }

            Section("Устройства") {
                NavigationLink {
                    HealthSettingsView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Health")
                        Text(healthEnabled ? "Включено: шаги, калории, сон, пульс" : "Шаги и калории с iPhone и Apple Watch")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("health-settings")
            }

            Section("AI") {
                NavigationLink {
                    HomeAISettingsView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI на домашнем ПК")
                        Text(HomeAIConfig.validatedURL(homeAIURL) != nil
                             ? "Настроено"
                             : "Распознавание еды по фото через Ollama")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("home-ai-settings")
            }

            Section {
                NavigationLink {
                    DataCleanupView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Очистить данные")
                            .foregroundStyle(.red)
                        Text("Удалить старые записи; перед этим делается копия")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("data-cleanup")
            } header: {
                Text("Данные")
            }

            Section("О приложении") {
                NavigationLink("Источники и лицензии") {
                    SourcesView()
                }
                .accessibilityIdentifier("sources-settings")
            }
        }
        .midnightList()
        .navigationTitle("Настройки")
    }
}

/// Дневные цели по калориям и БЖУ.
struct NutritionGoalsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var goals: NutritionGoals
    private let initial: NutritionGoals

    init(current: NutritionGoals) {
        initial = current
        _goals = State(initialValue: current)
    }

    var body: some View {
        Form {
            Section {
                stepper("Калории", value: $goals.calories, unit: "ккал",
                        range: NutritionGoalsService.calorieRange, step: NutritionGoalsService.calorieStep)
            } footer: {
                if let note = NutritionGoalsService.gapNote(for: goals) {
                    Text(note)
                } else {
                    Text("БЖУ дают \(goals.caloriesFromMacros) ккал.")
                }
            }

            Section("Белки, жиры, углеводы") {
                stepper("Белки", value: $goals.protein, unit: "г",
                        range: NutritionGoalsService.proteinRange, step: NutritionGoalsService.macroStep)
                stepper("Жиры", value: $goals.fat, unit: "г",
                        range: NutritionGoalsService.fatRange, step: NutritionGoalsService.macroStep)
                stepper("Углеводы", value: $goals.carbs, unit: "г",
                        range: NutritionGoalsService.carbsRange, step: NutritionGoalsService.macroStep)
            }

            Section {
                Button("Посчитать калории по БЖУ") {
                    goals.calories = NutritionGoalsService.matchingCalories(for: goals)
                }
                .disabled(goals.calories == NutritionGoalsService.matchingCalories(for: goals))

                Button("Вернуть стартовые цели") {
                    goals = NutritionGoalsService.defaults
                }
                .disabled(goals == NutritionGoalsService.defaults)
            } footer: {
                Text("Цели — ваш личный ориентир, а не медицинская рекомендация. Они действуют для всех дней, в том числе для истории; записи дневника не меняются.")
            }
        }
        .midnightList()
        .navigationTitle("Цели питания")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    if NutritionGoalsService.save(goals, in: context) {
                        dismiss()
                    }
                }
                .fontWeight(.semibold)
                .disabled(goals == initial)
                .accessibilityIdentifier("save-nutrition-goals")
            }
        }
    }

    private func stepper(
        _ title: String,
        value: Binding<Int>,
        unit: String,
        range: ClosedRange<Int>,
        step: Int
    ) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Fmt.int(value.wrappedValue)) \(unit)")
                    .font(.body.monospacedDigit().weight(.semibold))
            }
        }
    }
}
