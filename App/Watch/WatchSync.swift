import Foundation
import WatchConnectivity

final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()
    var onChange: (() -> Void)?
    private var started = false

    func start() {
        guard WCSession.isSupported(), !started else { return }
        started = true
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if activationState == .activated {
            apply(session.receivedApplicationContext)
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }

    private func apply(_ context: [String: Any]) {
        guard !context.isEmpty else { return }
        if context["forget"] as? String == "1" {
            PairingStore.token = nil
            PairingStore.macName = ""
        } else if let encoded = context["token"] as? String,
                  let data = Data(base64Encoded: encoded),
                  data.count == LockMiniIDs.tokenLength {
            PairingStore.token = data
        }
        if let name = context["macName"] as? String {
            PairingStore.macName = name
        }
        DispatchQueue.main.async { [weak self] in
            self?.onChange?()
        }
    }
}
