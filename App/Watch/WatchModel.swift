import Combine
import Foundation

@MainActor
final class WatchModel: ObservableObject {
    @Published var code = ""
    @Published var status = "输入 Mac 上的配对码"
    @Published var busy = false
    @Published var isPaired = false

    func start() {
        reload()
        WatchSync.shared.onChange = { [weak self] in
            Task { @MainActor in
                self?.reload()
            }
        }
        WatchSync.shared.start()
    }

    func reload() {
        isPaired = PairingStore.token != nil
        if isPaired {
            let name = PairingStore.macName
            status = name.isEmpty ? Copy.pairedOK : "已配对\n\(name)"
        }
    }

    func pair() {
        let digits = String(code.filter { $0 >= "0" && $0 <= "9" }.prefix(6))
        code = digits
        guard digits.count == 6 else {
            status = Copy.badCode
            return
        }
        busy = true
        status = Copy.pairing
        Task {
            let outcome = await LockMiniClient.shared.pair(code: digits, showPowerAlert: true)
            busy = false
            if case .paired(let token, let name, let peripheralID) = outcome {
                PairingStore.token = token
                PairingStore.macName = name
                PairingStore.peripheralID = peripheralID
                isPaired = true
                status = name.isEmpty ? Copy.pairedOK : "已配对\n\(name)"
            } else {
                status = OutcomeCopy.line(for: outcome)
            }
        }
    }

    func lock() {
        busy = true
        status = Copy.locking
        Task {
            status = await WatchLockActions.lockNearby(showPowerAlert: true)
            isPaired = PairingStore.token != nil
            busy = false
        }
    }
}
