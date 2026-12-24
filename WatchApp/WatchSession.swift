import Foundation
import WatchConnectivity

/// Связь часов с iPhone. Сводка приходит через applicationContext, команды — сообщениями с ответом.
@MainActor
final class WatchSession: NSObject, ObservableObject {
    @Published private(set) var snapshot: WatchSnapshot?
    @Published private(set) var drafts: [WatchSetDraft] = []
    @Published var notice: String?
    @Published private(set) var isBusy = false
    @Published private(set) var isReachable = false

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        if let cached = WatchWire.decode(WatchSnapshot.self, from: session.receivedApplicationContext) {
            snapshot = cached
        }
    }

    func refresh() { send(.snapshot) }

    func parse(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        drafts = []
        send(.parseSets(text: clean))
    }

    func confirmDrafts() {
        let chosen = drafts
        drafts = []
        guard !chosen.isEmpty else { return }
        send(.logSets(chosen))
    }

    func discardDrafts() { drafts = [] }

    func addWater(_ milliliters: Int) { send(.addWater(milliliters: milliliters)) }

    private func send(_ request: WatchRequest) {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            notice = "iPhone недоступен. Держите его рядом и откройте FitLevel."
            return
        }
        isBusy = true
        session.sendMessage(WatchWire.encode(request), replyHandler: { reply in
            let decoded = WatchWire.decode(WatchReply.self, from: reply)
            Task { @MainActor in self.apply(decoded, for: request) }
        }, errorHandler: { _ in
            Task { @MainActor in
                self.isBusy = false
                self.notice = "Не удалось связаться с iPhone. Попробуйте ещё раз."
            }
        })
    }

    private func apply(_ reply: WatchReply?, for request: WatchRequest) {
        isBusy = false
        guard let reply else {
            notice = "iPhone ответил непонятно. Обновите FitLevel на iPhone."
            return
        }
        if reply.snapshot != .empty { snapshot = reply.snapshot }
        if case .parseSets = request { drafts = reply.drafts }
        if let message = reply.message, !(request == .snapshot && reply.ok) { notice = message }
    }
}

extension WatchSession: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
            if reachable { self.refresh() }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
            if reachable { self.refresh() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let value = WatchWire.decode(WatchSnapshot.self, from: applicationContext)
        Task { @MainActor in
            if let value { self.snapshot = value }
        }
    }
}
