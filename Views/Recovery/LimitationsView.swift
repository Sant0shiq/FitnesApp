import SwiftUI
import SwiftData

/// «Ограничения»: что беспокоит и чего избегать. Показывается в тренировке рядом с упражнениями.
struct LimitationsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TrainingLimitation.createdAt) private var limitations: [TrainingLimitation]
    @State private var editing: TrainingLimitation?
    @State private var adding = false
    @State private var pendingDeletion: [TrainingLimitation]?

    var body: some View {
        List {
            Section {
                if limitations.isEmpty {
                    Text("Пока ничего. Добавь, если что-то беспокоит: например, поясница или колено.")
                        .foregroundStyle(.secondary)
                }
                ForEach(limitations) { item in
                    Button { editing = item } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(TrainingLimits.line(item))
                                    .foregroundStyle(item.isActive ? Color.primary : Color.secondary)
                                if !item.doctorAdvice.isEmpty {
                                    Text("Врач: \(item.doctorAdvice)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if !item.isActive {
                                Text("выключено").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in pendingDeletion = offsets.map { limitations[$0] } }
            } footer: {
                Text("Приложение не ставит диагнозов и не заменяет врача. Эти заметки показываются в тренировке рядом с упражнениями, которые могут их задеть. \(TrainingLimits.safetyNote)")
            }
        }
        .midnightList()
        .navigationTitle("Ограничения")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Label("Добавить", systemImage: "plus.circle.fill") }
            }
        }
        .sheet(isPresented: $adding) { LimitationEditor(item: nil) }
        .sheet(item: $editing) { item in LimitationEditor(item: item) }
        .confirmDeletion($pendingDeletion, title: "Удалить ограничение?") { items in
            DataStore.perform(context, action: "delete limitations", failure: "Ограничение не удалено.") {
                for item in items { context.delete(item) }
            }
        }
    }
}

private struct LimitationEditor: View {
    let item: TrainingLimitation?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var area: LimitationArea = .back
    @State private var title = ""
    @State private var avoidNote = ""
    @State private var doctorAdvice = ""
    @State private var isActive = true

    var body: some View {
        NavigationStack {
            Form {
                Picker("Где", selection: $area) {
                    ForEach(LimitationArea.allCases) { Text($0.title).tag($0) }
                }
                TextField("Коротко, например «Поясница»", text: $title)
                TextField("Чего избегать или как облегчать", text: $avoidNote, axis: .vertical)
                TextField("Рекомендации врача (если есть)", text: $doctorAdvice, axis: .vertical)
                Toggle("Учитывать сейчас", isOn: $isActive)
            }
            .navigationTitle(item == nil ? "Новое ограничение" : "Ограничение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить") { save() } }
            }
            .onAppear {
                guard let item else { return }
                area = TrainingLimits.area(of: item)
                title = item.title
                avoidNote = item.avoidNote
                doctorAdvice = item.doctorAdvice
                isActive = item.isActive
            }
        }
        .formaColorScheme()
    }

    private func save() {
        let trimmed = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let saved = DataStore.perform(context, action: "save limitation", failure: "Ограничение не сохранено.") {
            let target = item ?? {
                let created = TrainingLimitation(areaRaw: area.rawValue, title: "")
                context.insert(created)
                return created
            }()
            target.areaRaw = area.rawValue
            target.title = trimmed(title)
            target.avoidNote = trimmed(avoidNote)
            target.doctorAdvice = trimmed(doctorAdvice)
            target.isActive = isActive
        }
        if saved { dismiss() }
    }
}
