import SwiftUI
import SwiftData

/// AI-тренер: чат с выбранным сервисом (Gemini, формат OpenAI, Claude) по сводке данных дневника. Переписка не сохраняется.
/// Дневник без AI работает как раньше; тренер сам ничего не записывает.
struct CoachChatView: View {
    @Query(sort: \MealEntry.date, order: .reverse) private var meals: [MealEntry]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \WaistEntry.date, order: .reverse) private var waists: [WaistEntry]
    @Query(sort: \DailyActivity.day, order: .reverse) private var activity: [DailyActivity]
    @Query private var settings: [UserSettings]
    @Environment(\.modelContext) private var context

    @State private var messages: [CoachMessage] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?
    @State private var showSettings = false
    @State private var showSummary = false
    @State private var hasKey = AICoachConfig.apiKey(for: AICoachConfig.provider()) != nil
    @State private var providerTitle = AICoachConfig.provider().title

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
                            Text("Чтобы тренер заработал, выберите сервис (Gemini, ChatGPT и другие с форматом OpenAI, Claude) и добавьте свой ключ API.")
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
                        Button("Что отправляется в \(providerTitle)") { showSummary = true }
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
                    .accessibilityLabel("Сервис и ключ")
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: refreshConfig) {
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
            stepsToday: activity.first.flatMap { calendar.isDateInToday($0.day) && $0.steps > 0 ? $0.steps : nil },
            fuel: TrainingFuel.current(in: context)
        )
        return CoachSummary.make(input)
    }

    private func refreshConfig() {
        let provider = AICoachConfig.provider()
        hasKey = AICoachConfig.apiKey(for: provider) != nil
        providerTitle = provider.title
    }

    private func send(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !sending else { return }
        let client: AICoachClient
        do {
            client = try AICoachConfig.client()
        } catch {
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
                let answer = try await client.reply(history: history, summary: context)
                messages.append(CoachMessage(role: .model, text: answer))
            } catch let failure as AICoachError {
                error = failure.errorDescription
            } catch {
                self.error = AICoachError.badResponse.errorDescription
            }
            sending = false
        }
    }
}

/// Выбор сервиса, ключ, модель и адрес (для формата OpenAI).
struct CoachSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AICoachConfig.providerKey) private var providerRaw = AIProvider.gemini.rawValue
    @AppStorage(AICoachConfig.openAIBaseURLKey) private var baseURL = AICoachConfig.defaultOpenAIBaseURL
    @State private var key = ""
    @State private var model = ""
    @State private var saved = false

    private var provider: AIProvider { AIProvider(rawValue: providerRaw) ?? .gemini }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Сервис", selection: $providerRaw) {
                        ForEach(AIProvider.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(provider.keyHint)
                }
                if provider == .openAI {
                    Section {
                        TextField("https://api.openai.com/v1", text: $baseURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Адрес API")
                    } footer: {
                        Text("Например: api.openai.com/v1, api.deepseek.com/v1, api.groq.com/openai/v1, openrouter.ai/api/v1. Для домашнего ПК с Ollama — http://адрес-ПК:11434/v1.")
                    }
                }
                Section {
                    SecureField(saved ? "Ключ сохранён — введите новый, чтобы заменить" : "Ключ API", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if saved {
                        Button("Удалить ключ", role: .destructive) {
                            KeychainStore.delete(account: provider.keyAccount)
                            saved = false
                        }
                    }
                } header: {
                    Text("Ключ \(provider.title)")
                } footer: {
                    Text("Ключ хранится только в Связке ключей этого iPhone и не попадает в резервные копии.")
                }
                Section {
                    TextField(provider.defaultModel.isEmpty ? "например, название из кабинета сервиса" : provider.defaultModel, text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Модель")
                } footer: {
                    Text(provider.defaultModel.isEmpty ? "Обязательно: точное название модели у выбранного сервиса." : "Пусто — \(provider.defaultModel).")
                }
            }
            .midnightList()
            .navigationTitle("AI-тренер")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: load)
            .onChange(of: providerRaw) { load() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save) }
            }
        }
    }

    private func load() {
        key = ""
        saved = AICoachConfig.apiKey(for: provider) != nil
        model = UserDefaults.standard.string(forKey: provider.modelDefaultsKey) ?? ""
    }

    private func save() {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { KeychainStore.save(trimmed, account: provider.keyAccount) }
        UserDefaults.standard.set(model.trimmingCharacters(in: .whitespaces), forKey: provider.modelDefaultsKey)
        dismiss()
    }
}

#Preview {
    NavigationStack { CoachChatView() }
        .modelContainer(for: AppSchema.models, inMemory: true)
}
