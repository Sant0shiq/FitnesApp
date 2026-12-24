import SwiftUI

/// Настройка ежедневных напоминаний: вода в течение дня и вечерняя запись еды.
struct DailyRemindersView: View {
    @AppStorage(DailyReminders.waterEnabledKey) private var waterEnabled = false
    @AppStorage(DailyReminders.waterStartKey) private var waterStart = DailyReminders.defaultWaterStart
    @AppStorage(DailyReminders.waterEndKey) private var waterEnd = DailyReminders.defaultWaterEnd
    @AppStorage(DailyReminders.waterEveryKey) private var waterEvery = DailyReminders.defaultWaterEvery
    @AppStorage(DailyReminders.diaryEnabledKey) private var diaryEnabled = false
    @AppStorage(DailyReminders.diaryHourKey) private var diaryHour = DailyReminders.defaultDiaryHour
    @AppStorage(DailyReminders.diaryMinuteKey) private var diaryMinute = 0
    @AppStorage(ProteinReminder.enabledKey) private var proteinEnabled = false
    @AppStorage(ProteinReminder.hourKey) private var proteinHour = ProteinReminder.defaultHour
    @Environment(\.modelContext) private var context

    @State private var denied = false

    private var hours: [Int] { Array(6...23) }

    var body: some View {
        List {
            Section {
                Toggle("Напоминать пить воду", isOn: $waterEnabled)
                    .accessibilityIdentifier("water-reminder-toggle")
                if waterEnabled {
                    Picker("С", selection: $waterStart) {
                        ForEach(hours, id: \.self) { Text("\($0):00").tag($0) }
                    }
                    Picker("До", selection: $waterEnd) {
                        ForEach(hours.filter { $0 >= waterStart }, id: \.self) { Text("\($0):00").tag($0) }
                    }
                    Picker("Как часто", selection: $waterEvery) {
                        ForEach(DailyReminders.waterIntervals, id: \.self) { Text("каждые \($0) ч").tag($0) }
                    }
                }
            } header: {
                Text("Вода")
            } footer: {
                if waterEnabled {
                    let list = DailyReminders.waterHours(start: waterStart, end: waterEnd, every: waterEvery)
                    Text("Напоминаний в день: \(list.count) (\(list.map { "\($0):00" }.joined(separator: ", "))).")
                }
            }

            Section {
                Toggle("Напоминать записать еду", isOn: $diaryEnabled)
                    .accessibilityIdentifier("diary-reminder-toggle")
                if diaryEnabled {
                    DatePicker("Время", selection: diaryTime, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Дневник")
            } footer: {
                Text("Раз в день вечером: проверить, всё ли съеденное записано.")
            }

            Section {
                Toggle("Напоминать добрать белок", isOn: $proteinEnabled)
                    .accessibilityIdentifier("protein-reminder-toggle")
                if proteinEnabled {
                    Picker("Время", selection: $proteinHour) {
                        ForEach(17...22, id: \.self) { Text("\($0):00").tag($0) }
                    }
                }
            } header: {
                Text("Белок")
            } footer: {
                Text("Вечером, если до цели по белку осталось 20 г и больше. Если уже добрал — не придёт. Считается по записям еды.")
            }

            if denied {
                Section {
                    Label("Уведомления для FitLevel выключены. Включите их в Настройках iPhone → Уведомления → FitLevel.", systemImage: "bell.slash")
                        .foregroundStyle(.orange)
                }
            }
        }
        .midnightList()
        .navigationTitle("Вода, дневник, белок")
        .onChange(of: waterEnabled) { _, _ in applyWater() }
        .onChange(of: waterStart) { _, newValue in
            if waterEnd < newValue { waterEnd = newValue }
            applyWater()
        }
        .onChange(of: waterEnd) { _, _ in applyWater() }
        .onChange(of: waterEvery) { _, _ in applyWater() }
        .onChange(of: diaryEnabled) { _, _ in applyDiary() }
        .onChange(of: diaryHour) { _, _ in applyDiary() }
        .onChange(of: diaryMinute) { _, _ in applyDiary() }
        .onChange(of: proteinEnabled) { _, _ in applyProtein() }
        .onChange(of: proteinHour) { _, _ in applyProtein() }
    }

    private var diaryTime: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: diaryHour, minute: diaryMinute, second: 0, of: .now) ?? .now },
            set: { date in
                diaryHour = Calendar.current.component(.hour, from: date)
                diaryMinute = Calendar.current.component(.minute, from: date)
            }
        )
    }

    private func applyWater() {
        Task { @MainActor in
            guard waterEnabled else {
                await DailyReminders.cancelWater()
                return
            }
            let ok = await DailyReminders.scheduleWater(start: waterStart, end: waterEnd, every: waterEvery)
            denied = !ok
            if !ok { waterEnabled = false }
        }
    }

    private func applyProtein() {
        Task { @MainActor in
            if proteinEnabled {
                let ok = await ProteinReminder.authorize()
                denied = !ok
                if !ok { proteinEnabled = false }
            }
            await ProteinReminder.refresh(in: context)
        }
    }

    private func applyDiary() {
        guard diaryEnabled else {
            DailyReminders.cancelDiary()
            return
        }
        Task { @MainActor in
            let ok = await DailyReminders.scheduleDiary(hour: diaryHour, minute: diaryMinute)
            denied = !ok
            if !ok { diaryEnabled = false }
        }
    }
}
