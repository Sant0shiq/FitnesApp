import Foundation
import ActivityKit

/// Запуск, продление и остановка Live Activity таймера отдыха.
/// Если Live Activities выключены или недоступны (например, IPA без виджета), ничего не происходит:
/// таймер внутри приложения работает как раньше.
@MainActor
enum RestLiveActivity {
    static let title = "Отдых между подходами"

    static func start(endDate: Date, total: Int) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = RestActivityAttributes.ContentState(endDate: endDate, total: total)
        let content = ActivityContent(state: state, staleDate: endDate)
        // Прежний таймер (если остался) убираем: на экране всегда один.
        end()
        _ = try? Activity.request(attributes: RestActivityAttributes(title: title), content: content, pushType: nil)
    }

    static func update(endDate: Date, total: Int) {
        let content = ActivityContent(state: RestActivityAttributes.ContentState(endDate: endDate, total: total), staleDate: endDate)
        for activity in Activity<RestActivityAttributes>.activities {
            Task { await activity.update(content) }
        }
    }

    /// Убирает таймер с экрана блокировки.
    static func end() {
        for activity in Activity<RestActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
