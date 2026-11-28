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

    @Published private(set) var displayAsleep: Bool?
    @Published private(set) var screenError: String?

    private let sync = PhoneSync()
    private var screenRead: Task<ClientOutcome, Never>?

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

    func monitorScreen() async {
        guard isPaired else { return }
        while !Task.isCancelled {
            await refreshScreen()
            do {
                try await Task.sleep(for: .seconds(3))
            } catch {
                return
            }
        }
    }

    private func refreshScreen() async {
        guard !busy, screenRead == nil, let token = PairingStore.token else { return }
        let peripheralID = PairingStore.peripheralID
        let read = Task {
            await LockMiniClient.shared.screen(token: token, peripheralID: peripheralID, perform: false)
        }
        screenRead = read
        let outcome = await read.value
        screenRead = nil
        guard !Task.isCancelled, !busy, PairingStore.token == token else { return }

        if case .displayStatus(let asleep) = outcome {
            displayAsleep = asleep
            screenError = nil
        } else {
            displayAsleep = nil
            screenError = OutcomeCopy.line(for: outcome)
        }
    }

    func controlScreen() {
        guard !busy, displayAsleep != nil, let token = PairingStore.token else { return }
        busy = true
        status = Copy.phoneWorking
        let read = screenRead
        let peripheralID = PairingStore.peripheralID
        Task {
            // Finish the in-flight read before using the shared Bluetooth client.
            if let read { _ = await read.value }
            let outcome = await LockMiniClient.shared.screen(token: token, peripheralID: peripheralID, perform: true)
            busy = false
            displayAsleep = nil
            status = OutcomeCopy.line(for: outcome)
            if case .rejected(.badToken) = outcome {
                clearPairing()
            } else {
                await refreshScreen()
            }
        }
    }

    func forget() {
        guard !busy else { return }
        clearPairing()
        status = Copy.phoneIntro
    }

    private func clearPairing() {
        PairingStore.forget()
        isPaired = false
        macName = ""
        displayAsleep = nil
        screenError = nil
        sync.pushForget()
    }
}
