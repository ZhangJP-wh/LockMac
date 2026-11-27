import Combine
import Foundation

@MainActor
final class PhoneModel: ObservableObject {
    @Published var code = ""
    @Published var status = Copy.phoneIntro
    @Published var watchStatus = ""
    @Published var busy = false
    @Published var isPaired = false
    @Published var macName = ""

    private let sync = PhoneSync()

    func start() {
        reload()
        sync.onWatchState = { [weak self] line in
            Task { @MainActor in
                self?.watchStatus = line
            }
        }
        sync.start()
    }

    func reload() {
        isPaired = PairingStore.token != nil
        macName = PairingStore.macName
        if isPaired && status == Copy.phoneIntro {
            status = Copy.pairedOK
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
            let outcome = await LockMiniClient.shared.pair(code: digits)
            busy = false
            switch outcome {
            case .paired(let token, let name, let peripheralID):
                PairingStore.token = token
                PairingStore.macName = name
                PairingStore.peripheralID = peripheralID
                isPaired = true
                macName = name
                status = Copy.pairedOK
                sync.push()
            default:
                status = OutcomeCopy.line(for: outcome)
            }
        }
    }

    func lock() {
        guard let token = PairingStore.token else {
            status = Copy.needPair
            isPaired = false
            return
        }
        busy = true
        status = Copy.locking
        Task {
            let outcome = await LockMiniClient.shared.lock(token: token)
            busy = false
            if case .locked(let id) = outcome {
                PairingStore.peripheralID = id
            }
            if case .rejected(.badToken) = outcome {
                PairingStore.forget()
                isPaired = false
            }
            status = OutcomeCopy.line(for: outcome)
        }
    }

    func forget() {
        PairingStore.forget()
        isPaired = false
        macName = ""
        status = Copy.phoneIntro
        sync.pushForget()
    }
}
