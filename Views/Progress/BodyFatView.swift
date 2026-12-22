import SwiftUI
import SwiftData

/// Процент жира по замерам (формула ВМС США). Ничего не записывает в базу:
/// шея и бёдра запоминаются на телефоне для удобства следующего расчёта.
struct BodyFatView: View {
    @Query(sort: \WaistEntry.date, order: .reverse) private var waists: [WaistEntry]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query private var settings: [UserSettings]

    @AppStorage("bodyFat.neckCm") private var neck = ""
    @AppStorage("bodyFat.hipsCm") private var hips = ""
    @State private var sex: BodySex = .male
    @State private var height = ""
    @State private var waist = ""
    @State private var didPrefill = false

    private func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    private var result: Result<Double, BodyFatEstimator.Failure>? {
        guard let h = number(height), let n = number(neck), let w = number(waist) else { return nil }
        do {
            return .success(try BodyFatEstimator.percent(sex: sex, heightCm: h, neckCm: n, waistCm: w, hipsCm: number(hips)))
        } catch let failure as BodyFatEstimator.Failure {
            return .failure(failure)
        } catch {
            return nil
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("Пол", selection: $sex) {
                    ForEach(BodySex.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                field("Рост", $height)
                field("Шея", $neck, hint: "под кадыком")
                field("Талия", $waist, hint: "на уровне пупка")
                if sex == .female {
                    field("Бёдра", $hips, hint: "по самой широкой части")
                }
            } header: {
                Text("Замеры, см")
            } footer: {
                Text("Мерьте утром, лента горизонтально, без втягивания живота.")
            }

            Section("Результат") {
                switch result {
                case .success(let percent):
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(Fmt.number(percent)) %")
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                        Text("Группа: \(BodyFatEstimator.category(percent: percent, sex: sex))")
                            .foregroundStyle(.secondary)
                        if let weight = weights.first?.weight {
                            let m = BodyFatEstimator.masses(weightKg: weight, percent: percent)
                            Text("При весе \(Fmt.kg(weight)): жир ≈ \(Fmt.kg(m.fat)), без жира ≈ \(Fmt.kg(m.lean))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("body-fat-result")
                case .failure(let failure):
                    Text(failure.errorDescription ?? "").foregroundStyle(.secondary)
                case nil:
                    Text("Введите замеры.").foregroundStyle(.secondary)
                }
            }

            Section {
                Text("Оценка по формуле ВМС США. Ошибка около 3–4%, поэтому смотрите на динамику раз в 2–4 недели, а не на одно число. Это не медицинское заключение.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .midnightList()
        .navigationTitle("Процент жира")
        .onAppear(perform: prefill)
    }

    private func field(_ title: String, _ text: Binding<String>, hint: String? = nil) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let hint { Text(hint).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer()
            TextField("см", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
    }

    private func prefill() {
        guard !didPrefill else { return }
        didPrefill = true
        if let s = settings.first {
            height = Fmt.compact(s.heightCm)
            if let saved = BodySex(rawValue: s.sexRaw) { sex = saved }
        }
        if let last = waists.first { waist = Fmt.compact(last.centimeters) }
    }
}

#Preview {
    NavigationStack { BodyFatView() }
        .modelContainer(for: AppSchema.models, inMemory: true)
}
