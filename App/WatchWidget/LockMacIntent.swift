import AppIntents
import Foundation

/// Runs on the Watch when the Control Center button is tapped.
/// Apple runs a control's intent in the widget extension, in the background.
enum WatchLockActions {
    static func lockNearby(showPowerAlert: Bool, wakeIfLocked: Bool = false) async -> String {
        guard let token = PairingStore.token else { return Copy.needPair }
        let outcome = await LockMiniClient.shared.lock(token: token, showPowerAlert: showPowerAlert, wakeIfLocked: wakeIfLocked)
        switch outcome {
        case .locked(let id), .alreadyLocked(let id), .displayWakeRequested(let id):
            PairingStore.peripheralID = id
        case .rejected(.badToken):
            PairingStore.forget()
        default:
            break
        }
        return OutcomeCopy.line(for: outcome)
    }
}

struct LockMacIntent: AppIntent {
    static var title: LocalizedStringResource = "锁定 Mac mini 或点亮锁屏"
    static var description = IntentDescription("人在 Mac mini 旁边时锁屏，或点亮已经锁定的屏幕。")

    /// Control Center runs this in the background on the Watch. Do not open the iPhone.
    static var supportedModes: IntentModes { [.background] }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = await WatchLockActions.lockNearby(showPowerAlert: false, wakeIfLocked: true)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}
