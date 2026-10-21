import SwiftUI
import SwiftData

/// Точка входа в приложение.
/// Здесь создаётся локальная база данных (SwiftData) — все данные хранятся только на iPhone.
@main
struct FitnessAppApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(for: AppSchema.models, inMemory: ProcessInfo.processInfo.arguments.contains("-ui-testing"))
    }
}
