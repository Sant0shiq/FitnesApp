import SwiftUI

/// FitLevel на Apple Watch: сводка дня, подходы голосом и вода.
/// Данные хранятся на iPhone; часы присылают команды через WatchConnectivity,
/// записывается только то, что пользователь подтвердил на часах.
@main
struct FormaWatchApp: App {
    @StateObject private var session = WatchSession()

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environmentObject(session)
        }
    }
}
