import SwiftUI
import SwiftData

/// Анкета: цель, пол, возраст, рост, вес, активность → норма калорий и БЖУ.
/// Цели меняются только после нажатия «Применить»; дневник и история веса не трогаются.
struct NormQuestionnaireView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var settings: [UserSettings]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    @State private var goal: BodyGoal = .lose
    @State private var sex: BodySex = .male
    @State private var age = 30
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var activity: ActivityLevel = .moderate
    @State private var loaded = false
    @State private var saved = false

    private var profile: BodyProfile? {
        guard let height = NumberParser.parse(heightText), let weight = NumberParser.parse(weightText) else { return nil }
        let p = BodyProfile(sex: sex, age: age, heightCm: height, weightKg: weight, activity: activity, goal: goal)
        return NutritionNormCalculator.isValid(p) ? p : nil
    }

    var body: some View {
        Form {
            Section("Цель") {
                Picker("Цель", selection: $goal) {
                    ForEach(BodyGoal.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("О себе") {
                Picker("Пол", selection: $sex) {
                    ForEach(BodySex.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Stepper("Возраст: \(age)", value: $age, in: NutritionNormCalculator.ageRange)
                HStack {
                    Text("Рост, см")
                    Spacer()
                    TextField("190", text: $heightText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("norm-height")
                }
                HStack {
                    Text("Вес, кг")
                    Spacer()
                    TextField("80", text: $weightText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("norm-weight")
                }
            }

            Section("Активность") {
                Picker("Активность", selection: $activity) {
                    ForEach(ActivityLevel.allCases) { level in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(level.title)
                            Text(level.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(level)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            if let profile {
                let norm = NutritionNormCalculator.norm(for: profile)
                Section {
                    LabeledContent("Основной обмен", value: "\(Fmt.int(norm.bmr)) ккал")
                    LabeledContent("Расход с активностью", value: "\(Fmt.int(norm.maintenance)) ккал")
                    LabeledContent("Норма на день", value: "\(Fmt.int(norm.goals.calories)) ккал")
                        .font(.headline)
                    Text("Белки \(norm.goals.protein) г · Жиры \(norm.goals.fat) г · Углеводы \(norm.goals.carbs) г")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Расчёт")
                } footer: {
                    Text("Формула Миффлина — Сан Жеора. Это ориентир для дневника, а не медицинская рекомендация. Цели можно поправить вручную в «Целях питания».")
                }

                Section {
                    Button {
                        saved = NutritionNormCalculator.apply(profile, norm: norm, in: context)
                        if saved { dismiss() }
                    } label: {
                        Text("Применить норму")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.onAccent)
                    .controlSize(.large)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("norm-apply")
                }
            } else {
                Section {
                    Text("Укажи рост (120–230 см) и вес (35–250 кг), чтобы увидеть расчёт.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .midnightList()
        .navigationTitle("Анкета и норма")
        .onAppear(perform: loadOnce)
    }

    /// Подставляет сохранённые ответы и последний вес.
    private func loadOnce() {
        guard !loaded else { return }
        loaded = true
        let s = settings.first
        let latestWeight = weights.first?.weight
        if let saved = NutritionNormCalculator.savedProfile(s, weightKg: latestWeight) {
            goal = saved.goal
            sex = saved.sex
            activity = saved.activity
        }
        if let s {
            age = min(max(s.age, NutritionNormCalculator.ageRange.lowerBound), NutritionNormCalculator.ageRange.upperBound)
            heightText = Fmt.number(s.heightCm, digits: 0)
        }
        if let w = latestWeight ?? s?.startWeight {
            weightText = Fmt.number(w)
        }
    }
}
