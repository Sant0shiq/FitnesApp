import SwiftUI
import SwiftData
import UserNotifications

/// Точка входа в приложение.
/// Здесь открывается локальная база данных (SwiftData) — все данные хранятся только на iPhone.
/// Если базу открыть не удалось, показывается экран ошибки; файл базы при этом не трогается.
@main
struct FitnessAppApp: App {
    private let database = AppDatabase.shared

    init() {
        Theme.applyBarAppearance()
        // Нажатие на уведомление «Системы» открывает её экран.
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch database {
                case .success(let container):
                    RootTabView()
                        .modelContainer(container)
                case .failure(let error):
                    DatabaseErrorView(error: error)
                }
            }
            .formaColorScheme()
        }
    }
}
