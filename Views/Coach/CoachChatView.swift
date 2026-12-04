import SwiftUI
import SwiftData

/// AI-тренер: чат с Gemini по сводке данных дневника. Переписка не сохраняется.
/// Дневник без AI работает как раньше; тренер сам ничего не записывает.
struct CoachChatView: View {
    @Query(sort: \MealEntry.date, order: .reverse) private var meals: [MealEntry]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \WaistEntry.date, order: .reverse) private var waists: [WaistEntry]
    @Query(sort: \DailyActivity.day, order: .reverse) private var activity: [DailyActivity]
    @Query private var settings: [UserSettings]

    @State private var messages: [CoachMessage] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?
    @State private var showSettings = false
    @State private var showSummary = false
    @State private var hasKey = GeminiConfig.apiKey != nil

    private let suggestions = [
        "Что мне поесть на ужин, чтобы добрать белок?",
        "Как у меня неделя по калориям?",
        "Что улучшить в тренировках?"
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List {
                    if !hasKey {
                        Section {
                            Text("Чтобы тренер заработал, добавьте свой ключ Gemini API. Его можно бесплатно создать в Google AI Studio.")
                            Button("Добавить ключ") { showSettings = true }
                        }
                    }
                    if messages.isEmpty && hasKey {
                        Section("Спросите, например") {
                            ForEach(suggestions, id: \.self) { text in
                                Button(text) { send(text) }
                            }
                        }
                    }
                    ForEach(messages) { message in
                        bubble(message)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .id(message.id)
                    }
                    if sending {
                        ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                    }
                    if let error {
                        Text(error).foregroundStyle(.secondary).listRowBackground(Color.clear)
                    }
                    Section {
                        Button("Что отправляется в Gemini") { showSummary = true }
                            .font(.footnote)
                    } footer: {
                        Text("Отправляется только вопрос и сводка цифр: норма, съеденное, тренировки, вес. Фото и заметки не отправляются. Советы не заменяют врача.")
                    }
                }
                .midnightList()
                .onChange(of: messages.count) {
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            inputBar
        }
        .background(MidnightBackground())
        .navigationTitle("AI-тренер")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showSettings = true } label: { Image(systemName: "key.fill") }
                    .accessibilityLabel("Ключ Gemini")
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: { hasKey = GeminiConfig.apiKey != nil }) {
            CoachSettingsView()
        }
        .sheet(isPresented: $showSummary) {
            NavigationStack {
                ScrollView {
                    Text(summary).font(.callout.monospaced()).padding().frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle("Сводка")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showSummary = false } } }
            }
            .presentationDetents([.medium])
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Вопрос тренеру", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.headline)
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 40, height: 40)
                    .background(Theme.accent, in: Circle())
            }
            .disabled(sending || !hasKey || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Отправить")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func bubble(_ message: CoachMessage) -> some View {
        HStack {
            if message.role == .user { Spacer(minLength: 40) }
            Text(message.text)
                .textSelection(.enabled)
                .padding(12)
                .foregroundStyle(message.role == .user ? Theme.onAccent : .primary)
                .background(
                    message.role == .user ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.ultraThinMaterial),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
            if message.role == .model { Spacer(minLength: 40) }
        }
    }

    // MARK: - Сводка и отправка

    private var summary: String {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: .now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let todayMeals = meals.filter { $0.date >= todayStart }
        let weekMeals = meals.filter { $0.date >= weekStart }
        let byDay = Dictionary(grouping: weekMeals) { calendar.startOfDay(for: $0.date) }
        let monthAgo = calendar.date(byAdding: .day, value: -30, to: .now) ?? .now
        let input = CoachSummaryInput(
            goals: Goals(settings: settings.first),
            today: todayMeals.reduce(.zero) { $0 + $1.nutrition },
            weekKcal: byDay.values.map { $0.reduce(0) { $0 + $1.kcal } },
            weekProtein: byDay.values.map { $0.reduce(0) { $0 + $1.protein } },
            workoutsWeek: workouts.filter { $0.date >= weekStart }.count,
            lastWorkoutTitle: workouts.first?.title,
            weightNow: weights.first?.weight,
            weightMonthAgo: weights.first { $0.date <= monthAgo }?.weight,
            waistNow: waists.first?.centimeters,
            stepsToday: activity.first.flatMap { calendar.isDateInToday($0.day) && $0.steps > 0 ? $0.steps : nil }
        )
        return CoachSummary.make(input)
    }

    private func send(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !sending else { return }
        guard let key = GeminiConfig.apiKey else {
            showSettings = true
            return
        }
        draft = ""
        error = nil
        messages.append(CoachMessage(role: .user, text: question))
        sending = true
        let history = messages
        let context = summary
        Task {
            do {
                let answer = try await GeminiClient(apiKey: key, model: GeminiConfig.model()).reply(history: history, summary: context)
                messages.append(CoachMessage(role: .model, text: answer))
            } catch let failure as GeminiError {
                error = failure.errorDescription
            } catch {
                self.error = GeminiError.badResponse.errorDescription
            }
            sending = false
        }
    }
}

/// Ключ Gemini API и модель.
struct CoachSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GeminiConfig.modelKey) private var model = GeminiConfig.defaultModel
    @State private var key = ""
    @State private var saved = GeminiConfig.apiKey != nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(saved ? "Ключ сохранён — введите новый, чтобы заменить" : "Ключ Gemini API", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if saved {
                        Button("Удалить ключ", role: .destructive) {
                            KeychainStore.delete(account: GeminiConfig.keyAccount)
                            saved = false
                        }
                    }
                } header: {
                    Text("Ключ")
                } footer: {
                    Text("Создайте ключ на aistudio.google.com → Get API key. Ключ хранится только в Связке ключей этого iPhone. На бесплатном уровне Google может использовать запросы для улучшения своих моделей; с включённой оплатой — нет.")
                }
                Section {
                    TextField("Модель", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Модель")
                } footer: {
                    Text("По умолчанию \(GeminiConfig.defaultModel).")
                }
            }
            .midnightList()
            .navigationTitle("Gemini")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { KeychainStore.save(trimmed, account: GeminiConfig.keyAccount) }
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack { CoachChatView() }
        .modelContainer(for: AppSchema.models, inMemory: true)
}
