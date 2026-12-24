import SwiftUI
import SwiftData

/// Точка входа в приложение.
/// Здесь открывается локальная база данных (SwiftData) — все данные хранятся только на iPhone.
/// Если базу открыть не удалось, показывается экран ошибки; файл базы при этом не трогается.
@main
struct FitnessAppApp: App {
    private let database = AppDatabase.shared

    init() {
        Theme.applyBarAppearance()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch database {
                case .success(let container):
                    if ProcessInfo.processInfo.arguments.contains("-ui-open-supplement-catalog") {
                        // Только для UI-теста: экран выбора добавок без вкладок и родительских экранов.
                        NavigationStack { SupplementCatalogView() }
                            .modelContainer(container)
                            .task { SupplementSeeder.seedIfNeeded(in: container.mainContext) }
                    } else {
                        RootTabView()
                            .modelContainer(container)
                    }
                case .failure(let error):
                    DatabaseErrorView(error: error)
                }
            }
            .formaColorScheme()
        }
    }
}
