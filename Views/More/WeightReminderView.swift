import SwiftUI

/// Настройка еженедельного напоминания о весе.
struct WeightReminderView: View {
    @AppStorage(WeightReminder.enabledKey) private var enabled = false
    @AppStorage(WeightReminder.weekdayKey) private var weekday = WeightReminder.defaultWeekday
    @AppStorage(WeightReminder.hourKey) private var hour = WeightReminder.defaultHour
    @AppStorage(WeightReminder.minuteKey) private var minute = 0

    @State private var denied = false

    var body: some View {
        List {
            Section {
                Toggle("Напоминать взвеситься", isOn: $enabled)
                    .accessibilityIdentifier("weight-reminder-toggle")
                if enabled {
                    Picker("День", selection: $weekday) {
                        ForEach(WeightReminder.weekdays, id: \.value) { item in
                            Text(item.title).tag(item.value)
                        }
                    }
                    DatePicker("Время", selection: timeBinding, displayedComponents: .hourAndMinute)
                }
            } footer: {
                Text("Раз в неделю, утром натощак — так вес точнее и не нервирует ежедневными колебаниями.")
            }

            if denied {
                Section {
                    Label("Уведомления для FitLevel выключены. Включи их в Настройках iPhone → Уведомления → FitLevel.", systemImage: "bell.slash")
                        .foregroundStyle(.orange)
                }
            }
        }
        .midnightList()
        .navigationTitle("Напоминание о весе")
        .onChange(of: enabled) { _, _ in apply() }
        .onChange(of: weekday) { _, _ in apply() }
        .onChange(of: hour) { _, _ in apply() }
        .onChange(of: minute) { _, _ in apply() }
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
            },
            set: { date in
                hour = Calendar.current.component(.hour, from: date)
                minute = Calendar.current.component(.minute, from: date)
            }
        )
    }

    private func apply() {
        guard enabled else {
            WeightReminder.cancel()
            return
        }
        Task { @MainActor in
            let ok = await WeightReminder.schedule(weekday: weekday, hour: hour, minute: minute)
            denied = !ok
            if !ok { enabled = false }
        }
    }
}
