import SwiftUI
import SwiftData

/// Запрос «открыть окно приёма с дозой и временем» для конкретной добавки.
struct IntakeSheetRequest: Identifiable {
    let id = UUID()
    let supplement: Supplement
}

/// Раздел «Добавки»: свой список добавок на сегодня, подсказки под цель, история.
/// Список собирает сам пользователь; подсказки только предлагают добавить.
struct SupplementsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Supplement.position) private var supplements: [Supplement]
    @Query private var settings: [UserSettings]
    @State private var intakeSheet: IntakeSheetRequest?

    private let today: Date

    /// - today: день, за который показываются отметки (по умолчанию — сегодня).
    /// Запрос приёмов за день живёт во вложенном SupplementsTodaySections, а не здесь, как в
    /// WaterView/DayWaterView. Раньше экран с переходами сам создавал запрос в init, и любой
    /// переход отсюда («Выбрать добавки», «История приёма») подвешивал приложение (UI-тесты).
    init(today: Date = DayRange.start(of: .now)) {
        self.today = DayRange.start(of: today)
    }

    var body: some View {
        List {
            SupplementsTodaySections(
                today: today,
                supplements: supplements,
                entryDate: entryDate,
                onAddWithDose: { intakeSheet = IntakeSheetRequest(supplement: $0) }
            )

            Section {
                NavigationLink {
                    SupplementCatalogView()
                } label: {
                    Label("Выбрать добавки", systemImage: "plus.circle")
                }
            }

            let suggestions = SupplementCatalog.suggestions(
                for: BodyGoal(rawValue: settings.first?.goalRaw ?? ""),
                supplements: supplements,
                limit: 3
            )
            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions) { item in
                        SupplementSuggestionRow(supplement: item.supplement, reason: item.reason) {
                            SupplementService.setActive(item.supplement, true, in: context)
                        }
                    }
                } header: {
                    Text("Может пригодиться под твою цель")
                } footer: {
                    Text(SupplementCatalog.disclaimer)
                }
            }

            Section {
                NavigationLink {
                    SupplementHistoryView()
                } label: {
                    Label("История приёма", systemImage: "clock.arrow.circlepath")
                }
            } footer: {
                Text("Это журнал приёма. Дозы — твои собственные настройки, приложение ничего не назначает.")
            }
        }
        .midnightList()
        .navigationTitle("Добавки")
        .sheet(item: $intakeSheet) { request in
            NavigationStack {
                IntakeEditorView(supplement: request.supplement, date: entryDate)
            }
        }
    }

    /// Время для новой отметки: сейчас, если экран открыт за сегодня.
    private var entryDate: Date {
        DayRange.entryDate(for: today)
    }
}

/// Счётчик «3 / 6 приняты» и «Мои добавки на сегодня». Приёмы за день загружаются здесь.
struct SupplementsTodaySections: View {
    @Environment(\.modelContext) private var context
    @Query private var intakesToday: [SupplementIntake]

    let today: Date
    let supplements: [Supplement]
    let entryDate: Date
    let onAddWithDose: (Supplement) -> Void

    init(today: Date, supplements: [Supplement], entryDate: Date, onAddWithDose: @escaping (Supplement) -> Void) {
        let start = DayRange.start(of: today)
        let end = DayRange.nextDayStart(after: today)
        self.today = start
        self.supplements = supplements
        self.entryDate = entryDate
        self.onAddWithDose = onAddWithDose
        _intakesToday = Query(
            filter: #Predicate<SupplementIntake> { $0.date >= start && $0.date < end },
            sort: \SupplementIntake.date
        )
    }

    var body: some View {
        let model = SupplementsTodayViewModel(supplements: supplements, intakesToday: intakesToday)

        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(model.takenCount) / \(model.totalCount)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("приняты")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Fmt.longDay(today).capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ProgressBar(
                    value: model.totalCount > 0 ? Double(model.takenCount) / Double(model.totalCount) : 0,
                    tint: .purple
                )
            }
            .padding(.vertical, 4)
        }

        Section {
            if model.rows.isEmpty {
                Text("Список пуст. Выбери свои добавки из справочника или добавь свою.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(model.rows) { row in
                    SupplementTodayRow(
                        row: row,
                        onTake: { _ = SupplementService.markTaken(row.supplement, in: context, now: entryDate) },
                        onAddWithDose: { onAddWithDose(row.supplement) },
                        onUndo: { SupplementService.undoLastIntake(of: row.supplement, on: today, in: context) }
                    )
                    .swipeActions(edge: .trailing) {
                        Button("Убрать", systemImage: "minus.circle") {
                            SupplementService.setActive(row.supplement, false, in: context)
                        }
                        .tint(.gray)
                    }
                }
            }
        } header: {
            Text("Мои добавки на сегодня")
        } footer: {
            Text("«Принял» записывает стандартную дозу один раз. Второй приём за день — через «…» → «Ещё один приём». Смахни влево, чтобы убрать добавку из списка: история приёма останется.")
        }
    }
}

/// Строка добавки в списке «Сегодня».
struct SupplementTodayRow: View {
    let row: SupplementsTodayViewModel.Row
    let onTake: () -> Void
    let onAddWithDose: () -> Void
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.supplement.name)
                    .font(.body.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            if row.isTaken {
                VStack(alignment: .trailing, spacing: 2) {
                    Label(times, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.accent)
                    if row.intakes.count > 1 {
                        Text("приёмов: \(row.intakes.count)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Menu {
                    Button("Ещё один приём…", systemImage: "plus") { onAddWithDose() }
                    Button("Отменить последний приём", systemImage: "arrow.uturn.backward", role: .destructive) { onUndo() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                }
                .accessibilityLabel("Действия с приёмом")
            } else {
                Button("Принял") { onTake() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.onAccent)
                Menu {
                    Button("Указать дозу и время…", systemImage: "square.and.pencil") { onAddWithDose() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                }
                .accessibilityLabel("Принял с другой дозой")
            }
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        var parts = [row.supplement.doseText]
        if !row.supplement.timeOfDay.isEmpty { parts.append(row.supplement.timeOfDay) }
        if !row.supplement.note.isEmpty { parts.append(row.supplement.note) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// «08:15» или «08:15, 13:40»
    private var times: String {
        row.intakes
            .map { $0.date.formatted(date: .omitted, time: .shortened) }
            .joined(separator: ", ")
    }
}

#Preview {
    NavigationStack {
        SupplementsView()
    }
    .modelContainer(for: AppSchema.models, inMemory: true)
}
