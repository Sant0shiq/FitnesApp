import SwiftUI
import SwiftData

/// «Сон и самочувствие»: сон за ночь и короткий чек-ин. Личные записи, только на телефоне.
struct RecoveryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SleepEntry.day, order: .reverse) private var sleep: [SleepEntry]
    @Query(sort: \MoodCheckIn.date, order: .reverse) private var checkIns: [MoodCheckIn]

    @State private var hours = 7.5
    @State private var quality = 0
    @State private var awakenings = 0
    @State private var mood = 0
    @State private var stress = 0
    @State private var energy = 0
    @State private var pendingSleep: [SleepEntry]?
    @State private var pendingCheckIns: [MoodCheckIn]?
    @State private var savedSleep = false
    @State private var savedCheckIn = false

    var body: some View {
        List {
            summarySection
            sleepSection
            checkInSection
            historySection
        }
        .midnightList()
        .navigationTitle("Сон и самочувствие")
        .navigationBarTitleDisplayMode(.inline)
        .confirmDeletion($pendingSleep, title: "Удалить запись сна?") { items in
            delete(items)
        }
        .confirmDeletion($pendingCheckIns, title: "Удалить запись самочувствия?") { items in
            delete(items)
        }
        .onAppear(perform: loadToday)
    }

    // MARK: - Разделы

    private var summarySection: some View {
        Section {
            HStack {
                value("Сон за 7 дней", RecoveryLog.averageSleep(sleep).map { "\(Fmt.compact($0)) ч" })
                value("Энергия", RecoveryLog.average(checkIns, \.energy).map { "\(Fmt.compact($0)) из 5" })
                value("Стресс", RecoveryLog.average(checkIns, \.stress).map { "\(Fmt.compact($0)) из 5" })
            }
            if let note = RecoveryLog.sleepNote(sleep) {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            Text("Это самонаблюдение, а не медицинская оценка. Записи хранятся только на этом телефоне.")
        }
    }

    private var sleepSection: some View {
        Section {
            Stepper(value: $hours, in: RecoveryLog.hoursRange, step: 0.5) {
                HStack {
                    Text("Спал")
                    Spacer()
                    Text("\(Fmt.compact(hours)) ч").monospacedDigit().foregroundStyle(.secondary)
                }
            }
            scaleRow("Качество", value: $quality, low: "плохо", high: "отлично")
            Stepper(value: $awakenings, in: 0...10) {
                HStack {
                    Text("Просыпался")
                    Spacer()
                    Text("\(awakenings) раз").monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Button(savedSleep ? "Сохранено ✓" : "Сохранить сон за сегодня") { saveSleep() }
                .buttonStyle(.formaPrimary)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("save-sleep")
        } header: {
            Text("Сон прошлой ночью")
        } footer: {
            if let today = sleep.first, DayRange.isToday(today.day), RecoveryLog.isFromHealth(today) {
                Text("Сегодняшний сон пришёл из Здоровья (часы или iPhone). Можно поправить и сохранить вручную — тогда Здоровье его не перезапишет.")
            } else {
                Text("Если включено чтение Здоровья (Настройки → Apple Health), сон с часов подставится сам. Иначе — вручную, одна запись на день.")
            }
        }
    }

    private var checkInSection: some View {
        Section {
            scaleRow("Настроение", value: $mood, low: "плохо", high: "отлично")
            scaleRow("Энергия", value: $energy, low: "нет сил", high: "много")
            scaleRow("Стресс", value: $stress, low: "спокойно", high: "сильный")
            Button(savedCheckIn ? "Записано ✓" : "Записать самочувствие") { saveCheckIn() }
                .buttonStyle(.formaPrimary)
                .disabled(mood == 0 && energy == 0 && stress == 0)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("save-checkin")
        } header: {
            Text("Как ты сейчас")
        } footer: {
            Text("Можно отмечать несколько раз в день или пропускать. Если тяжело долго или есть мысли причинить себе вред — обратись к близким или в экстренную службу.")
        }
    }

    private var historySection: some View {
        Section("История") {
            if sleep.isEmpty && checkIns.isEmpty {
                Text("Пока нет записей").foregroundStyle(.secondary)
            }
            ForEach(sleep.prefix(14)) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Сон · \(Fmt.shortDate(entry.day))").font(.subheadline.weight(.semibold))
                    Text(sleepLine(entry) + (RecoveryLog.isFromHealth(entry) ? " · из Здоровья" : ""))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in pendingSleep = offsets.map { Array(sleep.prefix(14))[$0] } }
            ForEach(checkIns.prefix(14)) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Самочувствие · \(Fmt.dateTime(item.date))").font(.subheadline.weight(.semibold))
                    Text(checkInLine(item)).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in pendingCheckIns = offsets.map { Array(checkIns.prefix(14))[$0] } }
        }
    }

    // MARK: - Части

    private func scaleRow(_ title: String, value: Binding<Int>, low: String, high: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue == 0 ? "—" : "\(value.wrappedValue) из 5")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(RecoveryLog.scale, id: \.self) { point in
                    Button("\(point)") { value.wrappedValue = value.wrappedValue == point ? 0 : point }
                        .buttonStyle(.bordered)
                        .tint(value.wrappedValue == point ? Theme.accent : .secondary)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(title) \(point) из 5")
                }
            }
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func value(_ title: String, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(text ?? "—").font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sleepLine(_ entry: SleepEntry) -> String {
        var parts = ["\(Fmt.compact(entry.hours)) ч"]
        if entry.quality > 0 { parts.append("качество \(entry.quality)/5") }
        if entry.awakenings > 0 { parts.append("просыпался \(entry.awakenings)") }
        return parts.joined(separator: " · ")
    }

    private func checkInLine(_ item: MoodCheckIn) -> String {
        var parts: [String] = []
        if item.mood > 0 { parts.append("настроение \(item.mood)/5") }
        if item.energy > 0 { parts.append("энергия \(item.energy)/5") }
        if item.stress > 0 { parts.append("стресс \(item.stress)/5") }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    // MARK: - Действия

    private func loadToday() {
        guard let today = sleep.first, DayRange.isToday(today.day) else { return }
        hours = today.hours
        quality = today.quality
        awakenings = today.awakenings
    }

    private func saveSleep() {
        do {
            try RecoveryLog.saveSleep(day: .now, hours: hours, quality: quality, awakenings: awakenings, in: context)
            savedSleep = true
        } catch {
            SaveErrorPresenter.report("Сон не сохранён.")
        }
    }

    private func saveCheckIn() {
        do {
            try RecoveryLog.saveCheckIn(mood: mood, stress: stress, energy: energy, in: context)
            savedCheckIn = true
            mood = 0; stress = 0; energy = 0
        } catch {
            SaveErrorPresenter.report("Самочувствие не записано.")
        }
    }

    private func delete(_ items: [some PersistentModel]) {
        DataStore.perform(context, action: "delete recovery entries", failure: "Запись не удалена.") {
            for item in items { context.delete(item) }
        }
    }
}
