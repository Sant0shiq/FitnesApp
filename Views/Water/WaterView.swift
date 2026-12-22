import SwiftUI
import SwiftData

/// Раздел «Вода»: выбор дня + вода за этот день.
/// Открывается из «Ещё → Вода», с плитки «Вода» на главном экране и из истории.
struct WaterView: View {
    @Query private var settings: [UserSettings]
    @State private var selectedDay: Date

    /// - initialDay: какой день показать сразу (по умолчанию сегодня).
    init(initialDay: Date = .now) {
        _selectedDay = State(initialValue: DayRange.start(of: initialDay))
    }

    var body: some View {
        DayWaterView(day: selectedDay, goalMl: Goals(settings: settings.first).waterMl)
            .id(selectedDay)
            .safeAreaInset(edge: .top, spacing: 0) {
                DaySwitcher(day: $selectedDay)
            }
            .navigationTitle("Вода")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        WaterHistoryView()
                    } label: {
                        Label("История", systemImage: "calendar")
                    }
                }
            }
    }
}

/// Вода за один день. Записи загружаются из базы только за этот день.
struct DayWaterView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [WaterEntry]

    @State private var showCustomAmount = false
    @State private var showGoalEditor = false
    @State private var pendingDeletion: [WaterEntry]?

    let day: Date
    let goalMl: Int

    init(day: Date, goalMl: Int) {
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: day)
        _entries = Query(
            filter: #Predicate<WaterEntry> { $0.date >= start && $0.date < end },
            sort: \WaterEntry.date,
            order: .reverse
        )
        self.day = start
        self.goalMl = goalMl
    }

    var body: some View {
        let model = WaterDayViewModel(entries: entries, goalMl: goalMl)

        List {
            Section {
                summary(model)
                    .padding(.vertical, 6)

                HStack(spacing: 10) {
                    ForEach(WaterService.quickAmounts, id: \.self) { amount in
                        Button {
                            WaterService.add(amount, to: day, in: context)
                        } label: {
                            Text("+\(amount)")
                                .font(.headline.monospacedDigit())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.water)
                        .foregroundStyle(.black)
                        .controlSize(.large)
                        .accessibilityLabel("Добавить \(amount) миллилитров")
                    }
                }
                .listRowSeparator(.hidden)

                Button {
                    showCustomAmount = true
                } label: {
                    Label("Другой объём", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Section {
                if model.isEmpty {
                    Text("За этот день вода не записана")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.entries) { entry in
                        entryRow(entry)
                    }
                    .onDelete { offsets in
                        pendingDeletion = offsets.map { model.entries[$0] }
                    }
                }
            } header: {
                Text("Записи за день")
            } footer: {
                if !model.isEmpty {
                    Text("Ошиблись с объёмом? Смахни запись влево, чтобы удалить её, и добавь правильную.")
                }
            }

            Section {
                Button {
                    showGoalEditor = true
                } label: {
                    HStack {
                        Text("Цель на день")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(Fmt.int(goalMl)) мл")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .midnightList()
        .listStyle(.insetGrouped)
        .confirmDeletion($pendingDeletion, title: "Удалить запись воды?") { items in
            for entry in items where !entry.isDeleted {
                WaterService.delete(entry, in: context)
            }
        }
        .sheet(isPresented: $showCustomAmount) {
            WaterAmountView(day: day)
        }
        .sheet(isPresented: $showGoalEditor) {
            WaterGoalView(currentGoal: goalMl)
        }
    }

    private func summary(_ model: WaterDayViewModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Выпито", systemImage: "drop.fill")
                .font(.headline)
                .foregroundStyle(Theme.water)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.int(model.totalMl))
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("/ \(Fmt.int(model.goalMl)) мл")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ProgressBar(value: model.progress, tint: Theme.water)

            Text(model.isGoalReached ? "Цель на день выполнена" : "Осталось \(Fmt.int(model.remainingMl)) мл")
                .font(.subheadline)
                .foregroundStyle(model.isGoalReached ? Theme.positive : .secondary)
        }
    }

    private func entryRow(_ entry: WaterEntry) -> some View {
        HStack {
            Image(systemName: "drop.fill")
                .foregroundStyle(Theme.water)
            Text("+\(Fmt.int(entry.amountML)) мл")
                .font(.body.monospacedDigit())
            Spacer()
            Text(entry.date.formatted(date: .omitted, time: .shortened))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        WaterView()
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
    .preferredColorScheme(.dark)
}
