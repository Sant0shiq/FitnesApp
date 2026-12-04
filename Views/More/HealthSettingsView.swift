import SwiftUI
import SwiftData

/// «Apple Health»: включить чтение шагов, активных калорий, сна и пульса покоя.
/// Только чтение. Данные с Apple Watch приходят через Здоровье.
struct HealthSettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(HealthSync.enabledKey) private var enabled = false
    @AppStorage(HealthSync.lastSyncKey) private var lastSync: Double = 0

    @Query private var activityToday: [DailyActivity]

    @State private var vitals: HealthVitals?
    @State private var isWorking = false
    @State private var errorText: String?

    private let source: HealthDataSource

    init(source: HealthDataSource = HealthKitSource()) {
        self.source = source
        let start = Calendar.current.startOfDay(for: .now)
        _activityToday = Query(filter: #Predicate<DailyActivity> { $0.day >= start })
    }

    var body: some View {
        List {
            Section {
                Toggle("Синхронизация с Apple Health", isOn: Binding(
                    get: { enabled },
                    set: { newValue in
                        if newValue { connect() } else { enabled = false }
                    }
                ))
                .disabled(isWorking || !source.isAvailable)
                .accessibilityIdentifier("health-toggle")
            } footer: {
                Text("Читаем шаги, активные калории, сон и пульс покоя. В Здоровье ничего не записываем. Шаги и калории с Apple Watch приходят через Здоровье.")
            }

            if enabled {
                Section("Сегодня") {
                    valueRow("Шаги", value: activityToday.first.map { Fmt.int($0.steps) })
                    valueRow("Активные калории", value: activityToday.first.map { "\(Fmt.int($0.activeKcal)) ккал" })
                    valueRow("Сон за ночь", value: vitals?.sleepMinutes.map(Self.sleepText))
                    valueRow("Пульс покоя", value: vitals?.restingHeartRate.map { "\(Fmt.int($0)) уд/мин" })
                }

                Section {
                    Button {
                        refresh()
                    } label: {
                        if isWorking {
                            ProgressView()
                        } else {
                            Label("Обновить сейчас", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(isWorking)
                } footer: {
                    if lastSync > 0 {
                        Text("Последнее обновление: \(Fmt.dateTime(Date(timeIntervalSinceReferenceDate: lastSync))). Данные обновляются при каждом открытии приложения.")
                    }
                }
            }

            if !source.isAvailable {
                Section {
                    Text("Apple Health недоступен на этом устройстве.")
                        .foregroundStyle(.secondary)
                }
            }

            if let errorText {
                Section {
                    Label(errorText, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .midnightList()
        .navigationTitle("Apple Health")
        .task {
            if enabled { await loadVitals() }
        }
    }

    private func valueRow(_ title: String, value: String?) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value ?? "—")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    static func sleepText(_ minutes: Int) -> String {
        "\(minutes / 60) ч \(minutes % 60) мин"
    }

    private func connect() {
        isWorking = true
        errorText = nil
        Task { @MainActor in
            defer { isWorking = false }
            do {
                try await source.requestAuthorization()
                enabled = true
                try await HealthSync.sync(source: source, in: context)
                await loadVitals()
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? HealthSyncError.failed.errorDescription
            }
        }
    }

    private func refresh() {
        isWorking = true
        errorText = nil
        Task { @MainActor in
            defer { isWorking = false }
            do {
                try await HealthSync.sync(source: source, in: context)
                await loadVitals()
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? HealthSyncError.failed.errorDescription
            }
        }
    }

    private func loadVitals() async {
        vitals = try? await source.vitals(now: .now)
    }
}
