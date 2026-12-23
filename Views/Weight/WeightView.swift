import SwiftUI
import SwiftData

/// Раздел «Вес»: сводка, график, изменения, история.
struct WeightView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date, order: .reverse) private var entries: [WeightEntry]
    @Query private var settings: [UserSettings]

    @State private var period: ChartPeriod = .month
    @State private var showAdd = false
    @State private var editingEntry: WeightEntry?
    @State private var pendingDeletion: [WeightEntry]?

    var body: some View {
        let model = WeightViewModel(entries: entries, period: period, goals: Goals(settings: settings.first))

        Group {
            if entries.isEmpty {
                emptyState
            } else {
                list(model)
            }
        }
        .navigationTitle("Вес")
        .confirmDeletion($pendingDeletion, title: "Удалить запись веса?") { items in
            delete(items)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAdd = true
                } label: {
                    Label("Добавить вес", systemImage: "plus.circle.fill")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            WeightEditorView(lastWeight: entries.first?.weight)
        }
        .sheet(item: $editingEntry) { entry in
            WeightEditorView(entry: entry)
        }
    }

    // MARK: - Части экрана

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Пока нет взвешиваний", systemImage: "scalemass")
        } description: {
            Text("Взвешивайся утром натощак, после туалета. Так цифры будут сравнимы между собой.")
        } actions: {
            Button("Добавить вес") { showAdd = true }
                .buttonStyle(.formaPrimary)
        }
    }

    private func list(_ model: WeightViewModel) -> some View {
        List {
            Section {
                summary(model)
            }

            NormHintSection(daily: model.daily, settings: settings.first)

            Section {
                Picker("Период", selection: $period) {
                    ForEach(ChartPeriod.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                WeightChartView(daily: model.periodDaily, trend: model.periodTrend)
                    .padding(.vertical, 8)

                HStack {
                    valueColumn("Мин. за период", Fmt.kg(model.periodMin))
                    valueColumn("Макс. за период", Fmt.kg(model.periodMax))
                }
            } header: {
                Text("График")
            }

            Section {
                changeRow("За 7 дней", model.change7)
                changeRow("За 30 дней", model.change30)
                changeRow("За 90 дней", model.change90)
            } header: {
                Text("Изменение среднего веса")
            } footer: {
                Text("Сравнивается среднее за 7 дней, а не отдельные взвешивания: так вода и соль не искажают картину.")
            }

            Section {
                ForEach(entries) { entry in
                    Button {
                        editingEntry = entry
                    } label: {
                        historyRow(entry)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    pendingDeletion = offsets.map { entries[$0] }
                }
            } header: {
                Text("История")
            } footer: {
                Text("Нажми на запись, чтобы изменить. Смахни влево, чтобы удалить.")
            }
        }
        .midnightList()
    }

    private func summary(_ model: WeightViewModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.latestIsToday ? "Сегодня" : "Последнее")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(Fmt.kg(model.latest?.weight))
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                    if let latest = model.latest, !model.latestIsToday {
                        Text(Fmt.dateTime(latest.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                PaceBadge(status: model.status)
            }

            HStack {
                valueColumn("Среднее за 7 дней", Fmt.kg(model.average7))
                valueColumn("Изменение среднего", Fmt.signedKg(model.change7))
            }

            Text(model.statusMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private func valueColumn(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func changeRow(_ title: String, _ value: Double?) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(Fmt.signedKg(value))
                .font(.body.monospacedDigit().weight(.semibold))
                .foregroundStyle(color(for: value))
        }
    }

    private func historyRow(_ entry: WeightEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.dateTime(entry.date))
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(Fmt.kg(entry.weight))
                .font(.body.monospacedDigit().weight(.semibold))
        }
        .contentShape(Rectangle())
    }

    /// Снижение — зелёным, рост — оранжевым, нет данных — серым.
    private func color(for change: Double?) -> Color {
        guard let change else { return .secondary }
        if change < -0.05 { return .green }
        if change > 0.05 { return .orange }
        return .primary
    }

    private func delete(_ items: [WeightEntry]) {
        DataStore.perform(context, action: "delete entries", failure: "Запись веса не удалена.") {
            for entry in items where !entry.isDeleted {
                context.delete(entry)
            }
        }
    }
}

#Preview {
    NavigationStack {
        WeightView()
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
