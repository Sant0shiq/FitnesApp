import SwiftUI
import SwiftData
import Combine

/// Список комплексов йоги.
struct YogaListView: View {
    var body: some View {
        List {
            Section {
                ForEach(YogaFlows.all) { flow in
                    NavigationLink {
                        YogaSessionView(flow: flow)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(flow.title).font(.headline)
                            Text("\(flow.subtitle) · \(flow.minutes) мин").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("\(YogaFlows.safetyNote) Минуты занятия попадут в «Активность» на главной.")
            }
        }
        .midnightList()
        .navigationTitle("Йога")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Занятие: поза, подсказка и обратный отсчёт.
struct YogaSessionView: View {
    let flow: YogaFlow
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var remaining: Int
    @State private var running = false
    @State private var elapsed = 0
    @State private var finished = false
    @State private var confirmSave = false
    private let steps: [YogaStep]
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(flow: YogaFlow) {
        self.flow = flow
        let steps = YogaFlows.steps(flow)
        self.steps = steps
        _remaining = State(initialValue: steps.first?.seconds ?? 0)
    }

    private var minutesDone: Int { max(1, Int((Double(elapsed) / 60).rounded())) }

    var body: some View {
        VStack(spacing: 20) {
            Text(finished ? "Готово" : "Поза \(index + 1) из \(steps.count)")
                .font(.subheadline).foregroundStyle(.secondary)
            if finished {
                Text("\(minutesDone) мин йоги").font(.largeTitle.bold())
                Button("Записать в активность") { confirmSave = true }
                    .buttonStyle(.formaPrimary)
            } else {
                Text(steps[index].title)
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                Text(steps[index].cue)
                    .font(.body).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(timeText(remaining))
                    .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                HStack(spacing: 12) {
                    Button { move(-1) } label: { Image(systemName: "backward.fill") }
                        .buttonStyle(.formaGlass).disabled(index == 0)
                    Button(running ? "Пауза" : (elapsed == 0 ? "Начать" : "Продолжить")) { running.toggle() }
                        .buttonStyle(.formaPrimary)
                    Button { move(1) } label: { Image(systemName: "forward.fill") }
                        .buttonStyle(.formaGlass)
                }
            }
            if let note = flow.note { Text(note).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MidnightBackground())
        .navigationTitle(flow.title)
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(tick) { _ in step() }
        .onDisappear { running = false }
        .confirmationDialog("Записать \(minutesDone) мин йоги?", isPresented: $confirmSave, titleVisibility: .visible) {
            Button("Записать") { save() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Минуты добавятся к активности за сегодня.")
        }
    }

    private func step() {
        guard running, !finished else { return }
        elapsed += 1
        if remaining > 1 {
            remaining -= 1
        } else {
            move(1)
        }
    }

    private func move(_ delta: Int) {
        let next = index + delta
        if next >= steps.count {
            running = false
            finished = true
            return
        }
        index = max(0, next)
        remaining = steps[index].seconds
    }

    private func save() {
        do {
            try YogaFlows.logMinutes(minutesDone, in: context)
            dismiss()
        } catch {
            SaveErrorPresenter.report("Минуты йоги не записаны.")
        }
    }

    private func timeText(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
