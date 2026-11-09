import SwiftUI
import Observation
import Charts

// Проба покрывает то, что использует FitnessApp, кроме SwiftData:
// SwiftUI App, @Observable (Observation), #Predicate (Foundation), Charts, @State.

@Observable
final class ProbeCounter {
    var value = 0
}

struct ProbeSample: Identifiable {
    let id = UUID()
    let day: Int
    let kg: Double
}

@main
struct FormaProbeApp: App {
    var body: some Scene {
        WindowGroup {
            ProbeRootView()
        }
    }
}

struct ProbeRootView: View {
    @State private var counter = ProbeCounter()

    private let samples = (1...7).map { ProbeSample(day: $0, kg: 80 - Double($0) * 0.2) }

    private var heavyDays: [ProbeSample] {
        let predicate = #Predicate<ProbeSample> { $0.kg > 79.0 }
        return (try? samples.filter(predicate)) ?? []
    }

    var body: some View {
        NavigationStack {
            List {
                Section("xtool probe") {
                    Text("Сборка без macOS: OK")
                    Button("Нажато: \(counter.value)") { counter.value += 1 }
                    Text("#Predicate: \(heavyDays.count) из \(samples.count)")
                }
                Section("Charts") {
                    Chart(samples) { s in
                        LineMark(x: .value("День", s.day), y: .value("Вес", s.kg))
                    }
                    .frame(height: 160)
                }
                #if PROBE_SWIFTDATA
                Section("SwiftData") {
                    SwiftDataProbeView()
                }
                #endif
            }
            .navigationTitle("Forma probe")
        }
        #if PROBE_SWIFTDATA
        .modelContainer(for: ProbeItem.self, inMemory: true)
        #endif
    }
}
