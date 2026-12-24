import Foundation
import SwiftUI
#if canImport(AlarmKit)
import AlarmKit
#endif

/// Настоящий будильник «ШТРАФ» (AlarmKit, iOS 26 и новее): звонит на весь экран,
/// даже в беззвучном режиме и в «Не беспокоить». По желанию, нужно разрешение пользователя.
/// На старых iOS или без разрешения остаётся обычное уведомление.
enum PenaltyAlarm {
    static let enabledKey = "hunter.penaltyAlarm.enabled"
    static let idKey = "hunter.penaltyAlarm.id"

    static var isSupported: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        isSupported && defaults.bool(forKey: enabledKey)
    }

    /// Постоянный id будильника, чтобы новый заменял старый, а не копился.
    static func alarmID(_ defaults: UserDefaults = .standard) -> UUID {
        if let raw = defaults.string(forKey: idKey), let id = UUID(uuidString: raw) { return id }
        let id = UUID()
        defaults.set(id.uuidString, forKey: idKey)
        return id
    }

    /// Просит разрешение. true — можно ставить будильники.
    static func requestAuthorization() async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            do {
                return try await AlarmManager.shared.requestAuthorization() == .authorized
            } catch {
                return false
            }
        }
        #endif
        return false
    }

    /// Разрешение уже выдано (без запроса).
    static var isAuthorized: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return AlarmManager.shared.authorizationState == .authorized
        }
        #endif
        return false
    }

    /// Ставит будильник на дату. false — не получилось (нет iOS 26, разрешения или ошибка).
    @discardableResult
    static func schedule(at date: Date, defaults: UserDefaults = .standard) async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            guard isAuthorized else { return false }
            let id = alarmID(defaults)
            try? AlarmManager.shared.cancel(id: id)
            let alert = AlarmPresentation.Alert(
                title: "ШТРАФ: подъём",
                stopButton: AlarmButton(text: "Встаю", textColor: .white, systemImageName: "figure.mind.and.body")
            )
            let attributes = AlarmAttributes<PenaltyAlarmMetadata>(
                presentation: AlarmPresentation(alert: alert),
                metadata: PenaltyAlarmMetadata(),
                tintColor: Color(red: 1.0, green: 0.33, blue: 0.38)
            )
            let configuration = AlarmManager.AlarmConfiguration<PenaltyAlarmMetadata>(
                schedule: .fixed(date),
                attributes: attributes
            )
            do {
                _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
                return true
            } catch {
                return false
            }
        }
        #endif
        return false
    }

    static func cancel(defaults: UserDefaults = .standard) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            guard let raw = defaults.string(forKey: idKey), let id = UUID(uuidString: raw) else { return }
            try? AlarmManager.shared.cancel(id: id)
        }
        #endif
    }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct PenaltyAlarmMetadata: AlarmMetadata {}
#endif
