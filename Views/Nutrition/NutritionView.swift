import SwiftUI
import SwiftData

/// Запрос «открыть добавление продукта» с заранее выбранным приёмом пищи.
struct AddFoodRequest: Identifiable {
    let id = UUID()
    let mealType: MealType
}

/// Вкладка «Питание»: выбор дня + дневник питания за этот день.
struct NutritionView: View {
    @Query private var settings: [UserSettings]

    @State private var selectedDay: Date = DayRange.start(of: .now)
    @State private var addRequest: AddFoodRequest?
    @State private var showCalendar = false

    var body: some View {
        NavigationStack {
            DayNutritionView(day: selectedDay, goals: Goals(settings: settings.first)) { mealType in
                addRequest = AddFoodRequest(mealType: mealType)
            }
            .id(selectedDay)
            .safeAreaInset(edge: .top, spacing: 0) {
                dateBar
            }
            .navigationTitle("Питание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        addRequest = AddFoodRequest(mealType: .suggested())
                    } label: {
                        Label("Добавить продукт", systemImage: "plus.circle.fill")
                    }
                }
            }
            .sheet(item: $addRequest) { request in
                FoodPickerView(day: selectedDay, mealType: request.mealType)
            }
            .sheet(isPresented: $showCalendar) {
                calendarSheet
            }
            .onChange(of: selectedDay) { _, newValue in
                // Всегда храним начало дня, чтобы сравнения дат были точными.
                let dayStart = DayRange.start(of: newValue)
                if dayStart != newValue {
                    selectedDay = dayStart
                }
            }
        }
    }

    // MARK: - Переключатель дня

    private var isToday: Bool { DayRange.isToday(selectedDay) }

    private var dateBar: some View {
        HStack {
            Button {
                selectedDay = DayRange.shift(selectedDay, byDays: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Предыдущий день")

            Spacer()

            Button {
                showCalendar = true
            } label: {
                VStack(spacing: 1) {
                    Text(DayRange.title(for: selectedDay))
                        .font(.headline)
                    Text(Fmt.longDay(selectedDay))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Открыть календарь")

            Spacer()

            Button {
                selectedDay = DayRange.shift(selectedDay, byDays: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .disabled(isToday)
            .accessibilityLabel("Следующий день")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private var calendarSheet: some View {
        NavigationStack {
            DatePicker("Дата", selection: $selectedDay, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding()
                .navigationTitle("Выбери день")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Сегодня") {
                            selectedDay = DayRange.start(of: .now)
                            showCalendar = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { showCalendar = false }
                    }
                }
        }
        .presentationDetents([.large])
    }
}

/// Дневник питания за один день. Записи загружаются из базы только за этот день.
struct DayNutritionView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [MealEntry]
    @State private var editingEntry: MealEntry?
    @State private var pendingDeletion: [MealEntry]?

    let goals: Goals
    let onAdd: (MealType) -> Void

    init(day: Date, goals: Goals, onAdd: @escaping (MealType) -> Void) {
        let start = DayRange.start(of: day)
        let end = DayRange.nextDayStart(after: day)
        _entries = Query(
            filter: #Predicate<MealEntry> { $0.date >= start && $0.date < end },
            sort: \MealEntry.date
        )
        self.goals = goals
        self.onAdd = onAdd
    }

    var body: some View {
        let model = NutritionDayViewModel(entries: entries, goals: goals)

        List {
            Section {
                NutritionSummaryCard(totals: model.totals, goals: goals)
                    .padding(.vertical, 6)

                Button {
                    onAdd(.suggested())
                } label: {
                    Label("Добавить продукт", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .foregroundStyle(.black)
                .controlSize(.large)
                .listRowSeparator(.hidden)
            }

            ForEach(MealType.allCases) { type in
                Section {
                    ForEach(model.entries(for: type)) { entry in
                        Button {
                            editingEntry = entry
                        } label: {
                            MealEntryRow(entry: entry)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let items = model.entries(for: type)
                        pendingDeletion = offsets.map { items[$0] }
                    }

                    Button {
                        onAdd(type)
                    } label: {
                        Label("Добавить в \(type.title.lowercased())", systemImage: "plus.circle")
                            .font(.subheadline)
                    }
                } header: {
                    mealHeader(type, totals: model.totals(for: type))
                }
            }

            if !model.isEmpty {
                Section {
                    EmptyView()
                } footer: {
                    Text("Нажми на запись, чтобы изменить граммы или значения. Смахни влево, чтобы удалить.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .confirmDeletion($pendingDeletion, title: "Удалить запись о еде?") { items in
            delete(items)
        }
        .sheet(item: $editingEntry) { entry in
            NavigationStack {
                MealEntryFormView(entry: entry)
            }
        }
    }

    private func mealHeader(_ type: MealType, totals: NutritionValues) -> some View {
        HStack {
            Label(type.title, systemImage: type.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Spacer()
            if totals.kcal > 0 {
                Text("\(Fmt.int(totals.kcal)) ккал · Б \(Fmt.int(totals.protein))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
    }

    private func delete(_ items: [MealEntry]) {
        DataStore.perform(context, action: "delete entries", failure: "Запись о еде не удалена.") {
            for entry in items where !entry.isDeleted {
                context.delete(entry)
            }
        }
    }
}

#Preview {
    NutritionView()
        .modelContainer(for: AppSchema.models, inMemory: true)
        .preferredColorScheme(.dark)
}
