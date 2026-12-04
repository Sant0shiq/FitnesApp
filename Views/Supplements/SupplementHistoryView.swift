import SwiftUI
import SwiftData

/// Записи одного дня.
struct IntakeDayGroup: Identifiable {
    let day: Date
    let items: [SupplementIntake]
    var id: Date { day }
}

/// История приёма добавок по дням: что, сколько и во сколько.
/// Показывает сохранённые в записи название и дозу, поэтому старые записи
/// не меняются после правки или удаления добавки.
struct SupplementHistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SupplementIntake.date, order: .reverse) private var intakes: [SupplementIntake]
    @State private var editingIntake: SupplementIntake?
    @State private var pendingDeletion: [SupplementIntake]?

    var body: some View {
        let days = Dictionary(grouping: intakes) { DayRange.start(of: $0.date) }
            .map { entry in
                IntakeDayGroup(day: entry.key, items: entry.value.sorted { $0.date < $1.date })
            }
            .sorted { $0.day > $1.day }

        Group {
            if intakes.isEmpty {
                ContentUnavailableView(
                    "Пока нет записей",
                    systemImage: "pills",
                    description: Text("Отметки «Принял» появятся здесь.")
                )
            } else {
                List {
                    ForEach(days) { group in
                        Section {
                            ForEach(group.items) { intake in
                                Button {
                                    editingIntake = intake
                                } label: {
                                    IntakeRow(intake: intake)
                                }
                                .buttonStyle(.plain)
                            }
                            .onDelete { offsets in
                                pendingDeletion = offsets.map { group.items[$0] }
                            }
                        } header: {
                            Text("\(DayRange.title(for: group.day)), \(Fmt.shortDate(group.day))")
                        }
                    }
                }
                .midnightList()
            }
        }
        .navigationTitle("История приёма")
        .confirmDeletion($pendingDeletion, title: "Удалить отметку приёма?") { items in
            for intake in items where !intake.isDeleted {
                SupplementService.delete(intake, in: context)
            }
        }
        .sheet(item: $editingIntake) { intake in
            NavigationStack {
                IntakeEditorView(intake: intake)
            }
        }
    }
}

/// Строка записи: «Креатин · 5 г · 08:15».
struct IntakeRow: View {
    let intake: SupplementIntake

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(intake.supplementName)
                Text(intake.doseText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(intake.date.formatted(date: .omitted, time: .shortened))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}
