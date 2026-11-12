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
        // Не сохранилось — запись остаётся в контексте и сохранится со следующим действием.
        try? DataStore.save(context, reason: "create settings")
        return settings
    }
}

/// Сохранение встроенных справочников при запуске. Ошибка пишется в лог, добавленное откатывается:
/// при следующем запуске справочник дополнится заново, без дублей.
func saveSeed(_ context: ModelContext, reason: String) {
    do {
        try DataStore.save(context, reason: reason)
    } catch {
        context.rollback()
    }
}
