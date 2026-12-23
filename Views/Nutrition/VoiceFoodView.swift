import SwiftUI
import SwiftData

/// Еда голосом: «150 грамм гречки, два яйца и чашка кофе».
/// Распознанное показывается списком; в дневник попадает только то, что пользователь подтвердил.
struct VoiceFoodView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Food.name) private var foods: [Food]
    @StateObject private var speech = SpeechRecognizer()

    let day: Date
    let mealType: MealType
    var onSaved: () -> Void = {}

    @State private var typed = ""
    @State private var rows: [Row] = []

    struct Row: Identifiable {
        let id = UUID()
        var item: VoiceFoodItem
        var grams: String
        var include: Bool
    }

    private var phrase: String { speech.transcript.isEmpty ? typed : speech.transcript }

    var body: some View {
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
                    .accessibilityIdentifier("voice-mic")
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
                TextField("или напишите: 150 г гречки, 2 яйца", text: $typed, axis: .vertical)
                Button("Разобрать", action: parse)
                    .disabled(phrase.trimmingCharacters(in: .whitespaces).isEmpty)
            } footer: {
                Text("Говорите названия и количество: граммы, штуки, порции, чашки, косы.")
            }

            if !rows.isEmpty {
                Section("Проверьте перед добавлением") {
                    ForEach($rows) { $row in
                        HStack(spacing: 10) {
                            Toggle("", isOn: $row.include)
                                .labelsHidden()
                                .disabled(row.item.foodName == nil)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.item.foodName ?? "Не найдено: «\(row.item.phrase)»")
                                    .foregroundStyle(row.item.foodName == nil ? .secondary : .primary)
                                Text(row.item.amountText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if row.item.foodName != nil {
                                TextField("г", text: $row.grams)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 64)
                                Text("г").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .midnightList()
        .navigationTitle("Голосом")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if selectedCount > 0 {
                Button(action: save) {
                    Text("Добавить в дневник: \(selectedCount)")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(Theme.onAccent)
                        .background(Theme.accent, in: Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .accessibilityIdentifier("voice-save")
            }
        }
        .onDisappear { speech.stop() }
    }

    private var statusText: String {
        switch speech.state {
        case .recording: return speech.isOnDevice ? "Слушаю… Распознавание на телефоне, без интернета." : "Слушаю…"
        case .denied: return "Нет доступа к микрофону или распознаванию речи. Разрешите в Настройках iPhone."
        case .unavailable: return "Распознавание речи сейчас недоступно. Напишите текстом ниже."
        case .idle: return "Нажмите и скажите, что съели. Нажмите ещё раз, чтобы закончить."
        }
    }

    private var selectedCount: Int {
        rows.filter { $0.include && $0.item.foodName != nil && grams(of: $0) > 0 }.count
    }

    private func grams(of row: Row) -> Double {
        Double(row.grams.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private func parse() {
        let refs = foods.filter { !$0.isDeleted }.map { VoiceFoodRef(name: $0.name, category: $0.category, gramsPerPiece: $0.gramsPerPiece) }
        rows = VoiceFoodParser.parse(phrase, foods: refs).map {
            Row(item: $0, grams: Fmt.compact($0.grams), include: $0.foodName != nil)
        }
    }

    private func save() {
        let chosen = rows.filter { $0.include && grams(of: $0) > 0 && grams(of: $0) <= 5000 }
        let saved = DataStore.perform(context, action: "add voice meals", failure: "Еда не добавлена.") {
            var eaten: [ShoppingNeed] = []
            for row in chosen {
                guard let name = row.item.foodName, let food = foods.first(where: { $0.name == name }) else { continue }
                let amount = grams(of: row)
                context.insert(MealEntry(
                    date: DayRange.entryDate(for: day),
                    mealType: mealType,
                    name: food.name,
                    grams: amount,
                    nutrition: food.nutrition(forGrams: amount)
                ))
                food.lastUsedAt = .now
                eaten.append(ShoppingNeed(name: food.name, grams: amount))
            }
            try PantryConsumption.consume(eaten, in: context)
        }
        if saved { onSaved() }
    }
}

#Preview {
    NavigationStack { VoiceFoodView(day: .now, mealType: .breakfast) }
        .modelContainer(for: AppSchema.models, inMemory: true)
}
