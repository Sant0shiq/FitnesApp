import SwiftUI
import SwiftData

/// Подходы голосом: «жим лёжа 80 на 8, потом 85 на 6», «подтягивания три по десять».
/// Распознанное показывается списком; в тренировку попадает только то, что пользователь подтвердил.
struct VoiceWorkoutView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = SpeechRecognizer()

    let workout: Workout

    @State private var typed = ""
    @State private var rows: [Row] = []
    @State private var saveError: String?

    struct Row: Identifiable {
        let id = UUID()
        var draft: VoiceSetDraft
        var exerciseKey: String
        var weight: String
        var reps: String
        var count: Int
        var include: Bool
    }

    private var phrase: String { speech.transcript.isEmpty ? typed : speech.transcript }

    private var exercises: [VoiceExerciseRef] {
        workout.orderedExercises.map { VoiceExerciseRef(key: $0.exerciseKey, name: $0.exerciseName) }
    }

    /// Упражнение, на котором пользователь сейчас: первое с невыполненным подходом.
    private var current: VoiceExerciseRef? {
        let items = workout.orderedExercises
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
                        .accessibilityIdentifier("voice-workout-mic")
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
                    TextField("или напишите: жим 80 на 8, 85 на 6", text: $typed, axis: .vertical)
                    Button("Разобрать", action: parse)
                        .disabled(phrase.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    Text("Можно: «80 на 8», «100 кг 5 раз», «три подхода по 10», «подтягивания 12». Без названия — текущее упражнение\(current.map { " (\($0.name))" } ?? "").")
                }

                if !rows.isEmpty {
                    Section("Проверьте перед записью") {
                        ForEach($rows) { $row in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Toggle("", isOn: $row.include).labelsHidden()
                                    Picker("Упражнение", selection: $row.exerciseKey) {
                                        Text("Выберите упражнение").tag("")
                                        ForEach(exercises, id: \.key) { exercise in
                                            Text(exercise.name).tag(exercise.key)
                                        }
                                    }
                                    .labelsHidden()
                                }
                                HStack(spacing: 8) {
                                    TextField("вес", text: $row.weight)
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 60)
                                    Text("кг ×").foregroundStyle(.secondary)
                                    TextField("повт.", text: $row.reps)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 44)
                                    Spacer()
                                    Stepper("подходов: \(row.count)", value: $row.count, in: 1...VoiceWorkoutParser.maxCount)
                                        .font(.caption)
                                        .fixedSize()
                                }
                                Text("«\(row.draft.phrase)»")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .midnightList()
            .navigationTitle("Подходы голосом")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selectedCount > 0 {
                    Button(action: save) {
                        Text("Записать подходов: \(selectedCount)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(Theme.onAccent)
                            .background(Theme.accent, in: Capsule())
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("voice-workout-save")
                }
            }
            .alert("Не удалось сохранить", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveError ?? "")
            }
            .onDisappear { speech.stop() }
        }
    }

    private var statusText: String {
        switch speech.state {
        case .recording: return speech.isOnDevice ? "Слушаю… Распознавание на телефоне, без интернета." : "Слушаю…"
        case .denied: return "Нет доступа к микрофону или распознаванию речи. Разрешите в Настройках iPhone."
        case .unavailable: return "Распознавание речи сейчас недоступно. Напишите текстом ниже."
        case .idle: return "Нажмите и скажите подход. Нажмите ещё раз, чтобы закончить."
        }
    }

    private func drafts() -> [VoiceSetDraft] {
        rows.compactMap { row in
            guard row.include, let exercise = exercises.first(where: { $0.key == row.exerciseKey }),
                  let reps = Int(row.reps), reps > 0, reps <= VoiceWorkoutParser.maxReps else { return nil }
            let weightText = row.weight.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
            let weight = weightText.isEmpty ? nil : Double(weightText)
            if !weightText.isEmpty, weight == nil { return nil }
            if let weight, weight < 0 || weight > VoiceWorkoutParser.maxWeight { return nil }
            return VoiceSetDraft(exercise: exercise, weight: weight, reps: reps, count: row.count, phrase: row.draft.phrase)
        }
    }

    private var selectedCount: Int { drafts().reduce(0) { $0 + $1.count } }

    private func parse() {
        rows = VoiceWorkoutParser.parse(phrase, exercises: exercises, current: current).map { draft in
            Row(
                draft: draft,
                exerciseKey: draft.exercise?.key ?? "",
                weight: draft.weight.map { Fmt.compact($0) } ?? "",
                reps: "\(draft.reps)",
                count: draft.count,
                include: draft.exercise != nil
            )
        }
    }

    private func save() {
        do {
            try WorkoutService.logVoiceSets(drafts(), in: workout, context: context)
            dismiss()
        } catch {
            saveError = "Подходы не записаны. Попробуйте ещё раз."
        }
    }
}
