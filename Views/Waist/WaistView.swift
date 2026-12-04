import SwiftUI
import SwiftData

/// Раздел «Талия»: последний замер, изменения, график, история.
struct WaistView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WaistEntry.date, order: .reverse) private var entries: [WaistEntry]

    @State private var period: ChartPeriod = .quarter
    @State private var showAdd = false
    @State private var editingEntry: WaistEntry?
    @State private var pendingDeletion: [WaistEntry]?

    var body: some View {
        let model = WaistViewModel(entries: entries, period: period)

        Group {
            if entries.isEmpty {
                emptyState
            } else {
                list(model)
            }
        }
        .navigationTitle("Талия")
        .confirmDeletion($pendingDeletion, title: "Удалить замер талии?") { items in
            delete(items)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAdd = true
                } label: {
                    Label("Добавить замер", systemImage: "plus.circle.fill")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            WaistEditorView(lastValue: model.latest?.centimeters)
        }
        .sheet(item: $editingEntry) { entry in
            WaistEditorView(entry: entry)
        }
    }

    // MARK: - Части экрана

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Пока нет замеров", systemImage: "ruler")
        } description: {
            Text("Достаточно одного замера в неделю, утром до еды. Талия показывает, уходит ли жир, даже когда вес стоит.")
        } actions: {
            Button("Добавить замер") { showAdd = true }
                .buttonStyle(.formaPrimary)
        }
    }

    private func list(_ model: WaistViewModel) -> some View {
        List {
            Section {
                summary(model)
            }

            Section {
                changeRow("К прошлому замеру", model.changeFromPrevious)
                changeRow("За 7 дней", model.change7)
                changeRow("За 30 дней", model.change30)
            } header: {
                Text("Изменение")
            } footer: {
                Text("Последний замер сравнивается с замером примерно 7 или 30 дней назад (допуск ±3 и ±7 дней). Если такого замера нет, показано «Недостаточно данных».")
            }

            Section {
                Picker("Период", selection: $period) {
                    ForEach(ChartPeriod.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                WaistChartView(points: model.periodPoints)
                    .padding(.vertical, 8)

                HStack {
                    valueColumn("Мин. за период", Fmt.cm(model.periodMin))
                    valueColumn("Макс. за период", Fmt.cm(model.periodMax))
                }
            } header: {
                Text("График")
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

    private func summary(_ model: WaistViewModel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Последний замер")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Fmt.cm(model.latest?.centimeters))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.waist)
            if let latest = model.latest {
                Text(latest.date.formatted(date: .long, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
            if let value {
                Text(Fmt.signedCm(value))
                    .font(.body.monospacedDigit().weight(.semibold))
                    .foregroundStyle(color(for: value))
            } else {
                Text("Недостаточно данных")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func historyRow(_ entry: WaistEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(Fmt.cm(entry.centimeters))
                .font(.body.monospacedDigit().weight(.semibold))
        }
        .contentShape(Rectangle())
    }

    /// Уменьшение — зелёным, рост — оранжевым.
    private func color(for change: Double) -> Color {
        if change < -0.05 { return .green }
        if change > 0.05 { return .orange }
        return .primary
    }

    private func delete(_ items: [WaistEntry]) {
        DataStore.perform(context, action: "delete entries", failure: "Замер талии не удалён.") {
            for entry in items where !entry.isDeleted {
                context.delete(entry)
            }
        }
    }
}

#Preview {
    NavigationStack {
        WaistView()
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
