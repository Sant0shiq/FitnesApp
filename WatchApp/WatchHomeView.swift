import SwiftUI

/// Главный экран часов: тренировка (подход голосом), калории и вода.
struct WatchHomeView: View {
    @EnvironmentObject private var session: WatchSession
    @State private var phrase = ""
    @State private var askWater = false

    var body: some View {
        NavigationStack {
            List {
                workoutSection
                if !session.drafts.isEmpty { draftsSection }
                daySection
                if let notice = session.notice {
                    Section {
                        Text(notice).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("FitLevel")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if session.isBusy {
                        ProgressView()
                    } else {
                        Button { session.refresh() } label: { Image(systemName: "arrow.clockwise") }
                            .accessibilityLabel("Обновить")
                    }
                }
            }
            .confirmationDialog("Добавить 250 мл воды?", isPresented: $askWater, titleVisibility: .visible) {
                Button("Добавить 250 мл") { session.addWater(250) }
                Button("Отмена", role: .cancel) {}
            }
            .onAppear { session.refresh() }
        }
    }

    private var workoutSection: some View {
        Section("Тренировка") {
            if let title = session.snapshot?.workoutTitle {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if let current = session.snapshot?.currentExercise {
                        Text(current).font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("Подходов: \(session.snapshot?.completedSets ?? 0)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                // На часах поле ввода открывает диктовку.
                TextField("Подход голосом: 80 на 8", text: $phrase)
                    .onSubmit {
                        session.parse(phrase)
                        phrase = ""
                    }
            } else {
                Text("Начните тренировку на iPhone, тогда подходы можно говорить здесь.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var draftsSection: some View {
        Section("Проверьте") {
            ForEach(session.drafts) { draft in
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.exerciseName).font(.footnote.weight(.semibold))
                    Text(summary(draft)).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Button("Записать") { session.confirmDrafts() }
                .foregroundStyle(.black)
                .listRowBackground(Capsule().fill(Color.white))
            Button("Отмена", role: .cancel) { session.discardDrafts() }
        }
    }

    private var daySection: some View {
        Section("Сегодня") {
            if let snapshot = session.snapshot, snapshot.kcalGoal > 0 {
                LabeledContent("Ккал", value: "\(Int(snapshot.kcal.rounded())) / \(snapshot.kcalGoal)")
                LabeledContent("Вода", value: "\(snapshot.waterMl) / \(snapshot.waterGoal) мл")
            } else {
                Text("Откройте FitLevel на iPhone, чтобы увидеть сводку.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                askWater = true
            } label: {
                Label("Вода +250 мл", systemImage: "drop.fill")
            }
        }
    }

    private func summary(_ draft: WatchSetDraft) -> String {
        var text = draft.weight.map { "\(Self.number($0)) кг × \(draft.reps)" } ?? "\(draft.reps) повт."
        if draft.count > 1 { text += " · подходов: \(draft.count)" }
        return text
    }

    private static func number(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
    }
}
