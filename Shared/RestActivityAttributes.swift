import Foundation
import ActivityKit

/// Таймер отдыха на экране блокировки, в Dynamic Island и (на iOS 18) в Smart Stack Apple Watch.
/// Обратный отсчёт рисует система по `endDate`, поэтому приложению не нужно обновлять его каждую секунду.
struct RestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Когда отдых закончится.
        var endDate: Date
        /// На сколько секунд был запущен (для полоски).
        var total: Int
    }

    /// Подпись, например «Отдых между подходами».
    var title: String
}
