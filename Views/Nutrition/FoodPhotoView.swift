import SwiftUI
import SwiftData

/// Еда по фото: iPhone предлагает варианты из базы, пользователь выбирает,
/// дальше обычный экран порции считает калории. Фото не сохраняется.
/// Открывается внутри NavigationStack выбора продукта: выбранный продукт уходит в его
/// `navigationDestination(for: Food.self)`.
struct FoodPhotoView: View {
    @Query(sort: \Food.name) private var foods: [Food]

    let imageData: Data
    let day: Date
    let mealType: MealType
    let onSaved: () -> Void

    private enum AIState {
        case idle
        case loading
        case done([AIFoodGuess])
        case failed(String)
    }

    @State private var aiState: AIState = .idle
    @State private var preview: UIImage?
    @State private var candidates: [Food] = []
    @State private var isRecognizing = true
    @State private var failed = false
    @State private var search = ""

    var body: some View {
        List {
            Section {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 220)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
            }

            Section {
                if isRecognizing {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Смотрю, что на фото…")
                            .foregroundStyle(.secondary)
                    }
                } else if candidates.isEmpty {
                    Text(failed
                         ? "Не удалось распознать фото. Найдите блюдо в поиске ниже."
                         : "Не узнал блюдо. Найдите его в поиске ниже.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(candidates) { food in
                        NavigationLink(value: food) {
                            FoodPhotoRow(food: food)
                        }
                    }
                }
            } header: {
                Text("Похоже на")
            } footer: {
                Text("Распознавание на iPhone приблизительное и работает без интернета. Фото не сохраняется.")
            }

            Section {
                aiContent
            } header: {
                Text("AI на домашнем ПК")
            } footer: {
                if HomeAIConfig.isConfigured() {
                    Text("Оценка AI приблизительная: проверьте вес и цифры перед сохранением.")
                }
            }

            Section("Нет нужного? Найти в базе") {
                TextField("Например, сникерс", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                ForEach(searchResults) { food in
                    NavigationLink(value: food) {
                        FoodPhotoRow(food: food)
                    }
                }
            }
        }
        .midnightList()
        .navigationTitle("Еда по фото")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await recognize()
        }
    }

    @ViewBuilder
    private var aiContent: some View {
        if !HomeAIConfig.isConfigured() {
            Text("Не узнал или узнал не то? Подключите свой ПК с Ollama: «Ещё → Настройки → AI на домашнем ПК».")
                .foregroundStyle(.secondary)
        } else {
            switch aiState {
            case .idle:
                Button("Спросить AI на ПК") {
                    Task { await askAI() }
                }
                .accessibilityIdentifier("ask-home-ai")
            case .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("ПК думает… это может занять до минуты")
                        .foregroundStyle(.secondary)
                }
            case .failed(let message):
                Text(message)
                    .foregroundStyle(.red)
                Button("Повторить") {
                    Task { await askAI() }
                }
            case .done(let guesses):
                if guesses.isEmpty {
                    Text("AI не нашёл еду на фото.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(guesses) { guess in
                        if let food = HomeAIClient.matchingFood(for: guess, in: foods) {
                            NavigationLink(value: food) {
                                VStack(alignment: .leading, spacing: 2) {
                                    FoodPhotoRow(food: food)
                                    Text("найдено в базе")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } else {
                            NavigationLink {
                                MealEntryFormView(
                                    day: day,
                                    mealType: mealType,
                                    name: guess.name,
                                    grams: guess.grams,
                                    per100g: guess.per100g,
                                    onSaved: onSaved
                                )
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(guess.name)
                                        .foregroundStyle(.primary)
                                    Text("≈ \(Fmt.int(guess.per100g.kcal)) ккал на 100 г · оценка AI · ≈ \(Fmt.compact(guess.grams)) г")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func askAI() async {
        aiState = .loading
        do {
            let client = try HomeAIClient.fromSettings()
            aiState = .done(try await client.guesses(forImage: imageData))
        } catch {
            aiState = .failed((error as? HomeAIError)?.errorDescription ?? "Не удалось получить ответ от ПК.")
        }
    }

    private var searchResults: [Food] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return Array(foods.filter { $0.name.localizedCaseInsensitiveContains(query) }.prefix(20))
    }

    private func recognize() async {
        guard isRecognizing else { return }
        preview = ProgressPhotoService.thumbnail(from: imageData, side: 600)
        do {
            let labels = try await FoodPhotoRecognizer.labels(for: imageData)
            candidates = FoodPhotoRecognizer.candidates(for: labels, in: foods)
        } catch {
            failed = true
        }
        isRecognizing = false
        if candidates.isEmpty, HomeAIConfig.isConfigured(), case .idle = aiState {
            await askAI()
        }
    }
}

private struct FoodPhotoRow: View {
    let food: Food

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(food.name)
                .foregroundStyle(.primary)
            Text("\(Fmt.int(food.kcalPer100g)) ккал на 100 г")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
