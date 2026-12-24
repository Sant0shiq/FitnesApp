import Foundation
import SwiftData
import WatchConnectivity

/// Связь iPhone с приложением FitLevel на Apple Watch. Если часов или приложения на них нет,
/// ничего не делает. Данные не уходят дальше часов: только локальная связь WatchConnectivity.
final class PhoneWatchBridge: NSObject, WCSessionDelegate {
    static let shared = PhoneWatchBridge()

    /// Контейнер базы, к которому обращаются запросы с часов.
    private var container: ModelContainer?

    func activate(container: ModelContainer) {
        guard WCSession.isSupported() else { return }
        self.container = container
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Свежая сводка на часы (например, когда приложение уходит с экрана).
    @MainActor
    func push() {
        guard WCSession.isSupported(), let container else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        guard let snapshot = try? WatchCommandHandler.snapshot(in: container.mainContext) else { return }
        try? session.updateApplicationContext(WatchWire.encode(snapshot))
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let request = WatchWire.decode(WatchRequest.self, from: message) else {
            replyHandler([:])
            return
        }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let container = self?.container else {
                    replyHandler(WatchWire.encode(WatchReply(snapshot: .empty, message: "Откройте FitLevel на iPhone.", ok: false)))
                    return
                }
                let reply = WatchCommandHandler.handle(request, in: container.mainContext)
                replyHandler(WatchWire.encode(reply))
            }
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.push() }
            }
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Пользователь сменил часы: включаем связь с новыми.
        session.activate()
    }
}
