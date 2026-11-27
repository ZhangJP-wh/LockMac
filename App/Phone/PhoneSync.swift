import Foundation
import WatchConnectivity

final class PhoneSync: NSObject, WCSessionDelegate {
    var onWatchState: ((String) -> Void)?
    private enum Pending {
        case token
        case forget
    }
    private var pending: Pending?

    func start() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func push() {
        pending = .token
        deliver()
    }

    func pushForget() {
        pending = .forget
        deliver()
    }

    private func deliver() {
        guard let pending else { return }
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        if !session.isPaired {
            onWatchState?(Copy.noWatch)
            return
        }
        if !session.isWatchAppInstalled {
            onWatchState?(Copy.watchAppMissing)
            return
        }
        let token: String
        let forget: Bool
        switch pending {
        case .token:
            guard let stored = PairingStore.token else { return }
            token = stored.base64EncodedString()
            forget = false
        case .forget:
            token = ""
            forget = true
        }
        do {
            try session.updateApplicationContext([
                "token": token,
                "macName": forget ? "" : PairingStore.macName,
                "forget": forget ? "1" : "0"
            ])
            self.pending = nil
            onWatchState?(forget ? Copy.forgetLocal : Copy.sentToWatch)
        } catch {
            onWatchState?(Copy.watchSyncFailed)
        }
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if activationState == .activated {
            deliver()
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}
