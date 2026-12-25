import SwiftUI
import SwiftData

/// «Настройки → Очистить данные»: пользователь сам удаляет старые записи.
/// Удаляется только отмеченное, после слова-подтверждения и диалога; перед удалением —
/// проверенная резервная копия, из которой всё можно вернуть («Резервные копии»).
struct DataCleanupView: View {
    @Environment(\.modelContext) private var context

    @State private var selection = DataCleanup.Category.defaultSelection
    @State private var beforeDate = false
    @State private var cutoff = DayRange.shift(DayRange.start(of: .now), byDays: -30)
    @State private var counts: [DataCleanup.Category: Int] = [:]
    @State private var typed = ""
    @State private var confirming = false
    @State private var isRunning = false
    @State private var resultText: String?
    @State private var errorText: String?

    static let confirmWord = "УДАЛИТЬ"

    private var scope: DataCleanup.Scope { beforeDate ? .before(cutoff) : .all }

    /// В режиме «до даты» — только записи по датам.
    private var activeSelection: Set<DataCleanup.Category> {
        beforeDate ? selection.filter(\.isJournal) : selection
    }

    private var total: Int { activeSelection.reduce(0) { $0 + (counts[$1] ?? 0) } }

    private var canDelete: Bool {
        !isRunning && total > 0
            && typed.trimmingCharacters(in: .whitespaces).uppercased() == Self.confirmWord
    }

    var body: some View {
        List {
            Section {
                Picker("Период", selection: $beforeDate) {
                    Text("Всё").tag(false)
                    Text("До даты").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("cleanup-scope")
                if beforeDate {
                    DatePicker("Удалить записи до", selection: $cutoff, in: ...Date.now, displayedComponents: .date)
                        .accessibilityIdentifier("cleanup-date")
                }
            } header: {
                Text("Период")
            } footer: {
                Text(beforeDate
                     ? "Удалятся записи раньше выбранного дня. Сам этот день и всё после него останутся."
                     : "Удалятся все записи в отмеченных разделах, включая сегодняшние.")
            }

            Section("Записи") {
                ForEach(DataCleanup.Category.allCases.filter(\.isJournal)) { toggle($0) }
            }

            if !beforeDate {
                Section {
                    ForEach(DataCleanup.Category.allCases.filter { !$0.isJournal }) { toggle($0) }
                } header: {
                    Text("Мои настройки и списки")
                } footer: {
                    Text("По умолчанию не отмечены.")
                }
            }

            Section("Что не удаляется") {
                keep("Встроенные упражнения, база продуктов и список добавок", "books.vertical")
                keep("Резервные копии на телефоне и файлы, сохранённые в «Файлы»", "externaldrive")
                keep("Тема, напоминания, герой и его причёска", "paintpalette")
                keep("«Система»: уровень пересчитается по оставшимся записям. Начало режима переносится на дату очистки, чтобы за удалённые дни не было штрафов.", "bolt.shield")
                keep("Профиль в рейтинге на сервере остаётся, уровень там обновится при следующей отправке. Убрать себя из рейтинга: «Система → Рейтинг».", "trophy")
                keep("Начатая сегодня тренировка", "figure.strengthtraining.traditional")
            }

            Section {
                NavigationLink {
                    BackupsView()
                } label: {
                    Text("Сохранить копию в «Файлы» перед очисткой")
                }
            } footer: {
                Text("Перед удалением приложение само делает проверенную резервную копию. Она видна в «Резервные копии», но там хранятся только 3 последние копии. Чтобы старые данные точно не потерялись, сохраните ещё и файл копии в «Файлы».")
            }

            Section {
                HStack {
                    Text("Будет удалено")
                    Spacer()
                    Text("\(total) \(Self.recordsWord(total))")
                        .font(.body.monospacedDigit().weight(.semibold))
                        .accessibilityIdentifier("cleanup-total")
                }
                TextField("Напишите \(Self.confirmWord)", text: $typed)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("cleanup-confirm-word")
                Button(role: .destructive) {
                    confirming = true
                } label: {
                    if isRunning {
                        ProgressView()
                    } else {
                        Text("Удалить \(total) \(Self.recordsWord(total))")
                    }
                }
                .disabled(!canDelete)
                .accessibilityIdentifier("cleanup-delete")
            } header: {
                Text("Подтверждение")
            } footer: {
                if let resultText {
                    Text(resultText).accessibilityIdentifier("cleanup-result")
                } else if let errorText {
                    Text(errorText).foregroundStyle(.red)
                } else {
                    Text("Чтобы не удалить случайно, напишите слово \(Self.confirmWord) и подтвердите.")
                }
            }
        }
        .midnightList()
        .navigationTitle("Очистить данные")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: recount)
        .onChange(of: selection) { recount() }
        .onChange(of: beforeDate) { recount() }
        .onChange(of: cutoff) { recount() }
        .confirmationDialog(
            "Удалить \(total) \(Self.recordsWord(total))?",
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button("Удалить", role: .destructive, action: runCleanup)
                .accessibilityIdentifier("cleanup-delete-confirm")
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Сначала будет сделана резервная копия. Вернуть данные можно в «Резервные копии».")
        }
    }

    private func toggle(_ category: DataCleanup.Category) -> some View {
        Toggle(isOn: Binding(
            get: { selection.contains(category) },
            set: { on in
                if on { selection.insert(category) } else { selection.remove(category) }
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(category.title)
                    if let count = counts[category] {
                        Text("· \(count)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Text(category.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("cleanup-\(category.rawValue)")
    }

    private func keep(_ text: String, _ systemImage: String) -> some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(.secondary)
        }
    }

    private func recount() {
        resultText = nil
        counts = (try? DataCleanup.counts(Set(DataCleanup.Category.allCases), scope: scope, in: context)) ?? [:]
    }

    private func runCleanup() {
        errorText = nil
        resultText = nil
        isRunning = true
        defer { isRunning = false }
        let configuration = context.container.configurations.first
        let inMemory = configuration?.isStoredInMemoryOnly ?? true
        do {
            let result = try DataCleanup.run(
                activeSelection,
                scope: scope,
                in: context,
                storeURL: inMemory ? nil : configuration?.url,
                // База только в памяти (UI-тесты): копию сделать нельзя и незачем.
                requireBackup: !inMemory
            )
            typed = ""
            recount()
            resultText = "Удалено \(result.removed) \(Self.recordsWord(result.removed))."
                + (result.backup != nil ? " Копия до очистки — в «Резервные копии»." : "")
        } catch DataCleanup.Failure.backupFailed {
            errorText = "Не удалось сделать резервную копию (возможно, мало места). Ничего не удалено."
        } catch {
            errorText = "Не удалось удалить. Данные не изменились."
        }
    }

    static func recordsWord(_ count: Int) -> String {
        let mod10 = count % 10
        let mod100 = count % 100
        if mod10 == 1 && mod100 != 11 { return "запись" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "записи" }
        return "записей"
    }
}
