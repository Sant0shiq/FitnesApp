import Foundation
import Observation
import UIKit
import AudioToolbox

/// Таймер отдыха между подходами. Работает внутри приложения.
/// Время считается от момента окончания (endDate), поэтому, если свернуть приложение
/// и вернуться, оставшееся время будет правильным.
@Observable
final class RestTimerModel {
    static let presets = [60, 90, 120, 180]

    /// Когда отдых закончится. nil — таймер не запущен.
    private(set) var endDate: Date?
    /// Сколько секунд осталось.
    private(set) var remaining: Int = 0
    /// На сколько секунд был запущен.
    private(set) var total: Int = 0
    /// true несколько секунд после окончания — чтобы показать «Отдых окончен».
    private(set) var justFinished = false

    private var task: Task<Void, Never>?

    var isRunning: Bool { endDate != nil }

    /// Доля оставшегося времени 0…1 для полоски.
    var progress: Double {
        guard total > 0 else { return 0 }
        return Double(remaining) / Double(total)
    }

    func start(seconds: Int) {
        task?.cancel()
        total = seconds
        remaining = seconds
        justFinished = false
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        endDate = end
        Task { @MainActor in RestLiveActivity.start(endDate: end, total: seconds) }
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self else { return }
                if self.tick() { return }
            }
        }
    }

    /// Добавить время к идущему таймеру (например, +30 сек).
    func add(seconds: Int) {
        guard let endDate else { return }
        self.endDate = endDate.addingTimeInterval(TimeInterval(seconds))
        total += seconds
        remaining += seconds
        let end = endDate.addingTimeInterval(TimeInterval(seconds))
        let newTotal = total
        Task { @MainActor in RestLiveActivity.update(endDate: end, total: newTotal) }
    }

    func stop() {
        task?.cancel()
        task = nil
        endDate = nil
        remaining = 0
        justFinished = false
        Task { @MainActor in RestLiveActivity.end() }
    }

    /// Возвращает true, когда таймер закончился.
    private func tick() -> Bool {
        guard let endDate else { return true }
        let left = Int(endDate.timeIntervalSinceNow.rounded(.up))
        if left <= 0 {
            finish()
            return true
        }
        if left != remaining {
            remaining = left
        }
        return false
    }

    private func finish() {
        endDate = nil
        remaining = 0
        justFinished = true
        task = nil
        Task { @MainActor in RestLiveActivity.end() }
        // Вибрация и короткий сигнал.
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlayAlertSound(SystemSoundID(kSystemSoundID_Vibrate))
        // Через 4 секунды убираем надпись «Отдых окончен».
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !self.isRunning else { return }
            self.justFinished = false
        }
    }

    /// «1:30»
    static func format(_ seconds: Int) -> String {
        let value = max(seconds, 0)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
