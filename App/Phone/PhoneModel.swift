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
    /// True until this foreground visit has already tried to lock.
    private var lockOnNextOpen = true
    private var lockGeneration = 0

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

    /// Opening an already-paired app locks once. The pairing screen never calls this.
    func lockIfAlreadyPairedOnOpen() {
        guard lockOnNextOpen else { return }
        lockOnNextOpen = false
        guard PairingStore.token != nil else { return }
        lock()
    }

    func noteBackgrounded() {
        lockOnNextOpen = true
    }

    func lock() {
        guard !busy else { return }
        guard PairingStore.token != nil else {
            status = Copy.needPair
            isPaired = false
            return
        }
        busy = true
        status = Copy.locking
        lockGeneration += 1
        let generation = lockGeneration
        Task {
            let outcome = await NearbyLock.perform(showPowerAlert: true)
            guard generation == lockGeneration else { return }
            busy = false
            isPaired = PairingStore.token != nil
            macName = isPaired ? PairingStore.macName : ""
            status = OutcomeCopy.line(for: outcome)
        }
    }

    func forget() {
        lockGeneration += 1
        busy = false
        PairingStore.forget()
        isPaired = false
        macName = ""
        status = Copy.phoneIntro
        sync.pushForget()
    }
}
