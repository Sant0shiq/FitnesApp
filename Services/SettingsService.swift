import Foundation
import SwiftData

/// Следит за тем, чтобы в базе была ровно одна запись с настройками.
enum SettingsService {
    @discardableResult
    static func ensureSettings(in context: ModelContext) -> UserSettings {
        let descriptor = FetchDescriptor<UserSettings>()
        if let existing = (try? context.fetch(descriptor))?.first {
            return existing
        }
        let settings = UserSettings()
        context.insert(settings)
        try? context.save()
        return settings
    }
}
