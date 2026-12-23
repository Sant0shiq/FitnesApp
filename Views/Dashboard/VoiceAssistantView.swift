import SwiftUI
import SwiftData

/// Голосовой помощник с главной: одной фразой еда, вода, вес и подходы начатой тренировки.
/// «На завтрак овсянка и банан, 500 мл воды, вес 82,5, жим 80 на 8».
/// Всё распознанное показывается списком; записывается только отмеченное пользователем.
struct VoiceAssistantView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Food.name) private var foods: [Food]
    @Query(filter: #Predicate<Workout> { !$0.isFinished }, sort: \Workout.date, order: .reverse)
    private var openWorkouts: [Workout]
    @StateObject private var speech = SpeechRecognizer()

    @State private var typed = ""
    @State private var rows: [Row] = []
    @State private var existingWeight: WeightEntry?
    @State private var saveError: String?
    @State private var savedCount: Int?

    struct Row: Identifiable {
        let id = UUID()
        let command: VoiceCommand
        var include: Bool
    }

    private var phrase: String { speech.transcript.isEmpty ? typed : speech.transcript }

    /// Начатая и не законченная тренировка последних 12 часов: к ней относятся подходы.
    private var workout: Workout? {
        openWorkouts.first { Date.now.timeIntervalSince($0.date) < 12 * 3600 }
    }

    private var exercises: [VoiceExerciseRef] {
        workout?.orderedExercises.map { VoiceExerciseRef(key: $0.exerciseKey, name: $0.exerciseName) } ?? []
    }

    private var current: VoiceExerciseRef? {
        guard let items = workout?.orderedExercises else { return nil }
        let item = items.first { $0.orderedSets.contains { !$0.isCompleted } } ?? items.last
        return item.map { VoiceExerciseRef(key: $0.exerciseKey, name: $0.exerciseName) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 14) {
                        Button {
                            Task {
                                if speech.state == .recording {
                                    speech.stop()
                                    parse()
                                } else {
                                    await speech.start()
                                }
                            }
                        } label: {
                            Image(systemName: speech.state == .recording ? "stop.fill" : "mic.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(Theme.onAccent)
                                .frame(width: 84, height: 84)
                                .background(Theme.accent, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(speech.state == .recording ? "Остановить запись" : "Начать запись")
                        .accessibilityIdentifier("assistant-mic")
                        Text(statusText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        if !speech.transcript.isEmpty {
                            Text("«\(speech.transcript)»").font(.body.italic())
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                Section {
                    TextField("или напишите: 2 яйца, 500 мл воды, вес 82,5", text: $typed, axis: .vertical)
                        .accessibilityIdentifier("assistant-text")
                    Button("Разобрать", action: parse)
                        .disabled(phrase.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("assistant-parse")
                } footer: {
                    Text(footerText)
                }

                if !rows.isEmpty {
                    Section("Проверьте перед записью") {
                        ForEach($rows) { $row in
                            HStack(spacing: 10) {
                                Toggle("", isOn: $row.include)
                                    .labelsHidden()
                                    .disabled(!VoiceAssistantParser.isSaveable(row.command))
                                Image(systemName: icon(row.command))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(VoiceAssistantParser.title(row.command))
                                        .foregroundStyle(VoiceAssistantParser.isSaveable(row.command) ? .primary : .secondary)
                                    Text(detail(row.command))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .midnightList()
            .navigationTitle("Голосовой помощник")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selectedCount > 0 {
                    Button(action: save) {
                        Text("Записать: \(selectedCount)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(Theme.onAccent)
                            .background(Theme.accent, in: Capsule())
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("assistant-save")
                }
            }
            .alert("Не всё записано", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) { dismiss() }
            } message: {
                Text(saveError ?? "")
            }
            .onDisappear { speech.stop() }
        }
    }

    private var footerText: String {
        var text = "Можно сразу несколько: еда с количеством, «стакан воды», «вес 82,5»"
        if let current {
            text += ", подходы: «80 на 8» (сейчас \(current.name))."
        } else {
            text += ". Подходы — когда начата тренировка."
        }
        return text
    }

    private var statusText: String {
        switch speech.state {
        case .recording: return speech.isOnDevice ? "Слушаю… Распознавание на телефоне, без интернета." : "Слушаю…"
        case .denied: return "Нет доступа к микрофону или распознаванию речи. Разрешите в Настройках iPhone."
        case .unavailable: return "Распознавание речи сейчас недоступно. Напишите текстом ниже."
        case .idle: return "Нажмите и скажите, что записать. Нажмите ещё раз, чтобы закончить."
        }
    }

    private func icon(_ command: VoiceCommand) -> String {
        switch command {
        case .food(_, let meal): return meal.systemImage
        case .water: return "drop.fill"
        case .weight: return "scalemass.fill"
        case .sets: return "dumbbell.fill"
        case .unknown: return "questionmark.circle"
        }
    }

    private func detail(_ command: VoiceCommand) -> String {
        let text = VoiceAssistantParser.detail(command)
        if case .weight = command, let existingWeight {
            return text + " · заменит сегодняшний \(Fmt.kg(existingWeight.weight))"
        }
        return text
    }

    private var chosen: [VoiceCommand] {
        rows.filter { $0.include && VoiceAssistantParser.isSaveable($0.command) }.map(\.command)
    }

    private var selectedCount: Int { chosen.count }

    private func parse() {
        let refs = foods.filter { !$0.isDeleted }.map { VoiceFoodRef(name: $0.name, category: $0.category, gramsPerPiece: $0.gramsPerPiece) }
        let commands = VoiceAssistantParser.parse(
            phrase,
            foods: refs,
            exercises: exercises,
            current: current,
            defaultMeal: MealType.suggested()
        )
        // Вес — один за день: если сказали дважды, берём последнее.
        var seenWeight = false
        rows = Array(commands.reversed().compactMap { command -> Row? in
            if case .weight = command {
                if seenWeight { return nil }
                seenWeight = true
            }
            return Row(command: command, include: VoiceAssistantParser.isSaveable(command))
        }.reversed())
        existingWeight = try? WeightEditorViewModel(entry: nil, lastWeight: nil).sameDayEntry(in: context)
    }

    private func save() {
        let commands = chosen
        var failures: [String] = []

        // Еда и вода — одним сохранением.
        var mealCount = 0
        var waterCount = 0
        let simpleOK = DataStore.perform(context, action: "voice assistant", failure: "Еда и вода не записаны.") {
            var eaten: [ShoppingNeed] = []
            for command in commands {
                switch command {
                case .food(let item, let meal):
                    guard let name = item.foodName, let food = foods.first(where: { $0.name == name }) else { continue }
                    context.insert(MealEntry(
                        date: .now,
                        mealType: meal,
                        name: food.name,
                        grams: item.grams,
                        nutrition: food.nutrition(forGrams: item.grams)
                    ))
                    food.lastUsedAt = .now
                    eaten.append(ShoppingNeed(name: food.name, grams: item.grams))
                    mealCount += 1
                case .water(let ml, _):
                    context.insert(WaterEntry(date: .now, milliliters: ml))
                    waterCount += 1
                default:
                    break
                }
            }
            try PantryConsumption.consume(eaten, in: context)
        }
        if !simpleOK && (mealCount + waterCount) > 0 { failures.append("еда и вода") }

        for command in commands {
            guard case .weight(let kg, _) = command else { continue }
            let editor = WeightEditorViewModel(entry: nil, lastWeight: nil)
            editor.weightText = Fmt.number(kg)
            do {
                let existing = try editor.sameDayEntry(in: context)
                if !editor.save(in: context, replacing: existing) { failures.append("вес") }
            } catch {
                failures.append("вес")
            }
        }

        let drafts = commands.compactMap { command -> VoiceSetDraft? in
            if case .sets(let draft) = command { return draft }
            return nil
        }
        if !drafts.isEmpty {
            if let workout {
                do {
                    try WorkoutService.logVoiceSets(drafts, in: workout, context: context)
                } catch {
                    failures.append("подходы")
                }
            } else {
                failures.append("подходы (тренировка уже закончена)")
            }
        }

        if failures.isEmpty {
            dismiss()
        } else {
            saveError = "Не записано: \(failures.joined(separator: ", ")). Остальное сохранено."
        }
    }
}

#Preview {
    VoiceAssistantView()
        .modelContainer(for: AppSchema.models, inMemory: true)
}
