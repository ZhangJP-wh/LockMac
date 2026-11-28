import AppIntents
import Foundation

/// Runs on the Watch when the Control Center button is tapped.
/// Apple runs a control's intent in the widget extension, in the background.
enum WatchLockActions {
    static func lockNearby(showPowerAlert: Bool) async -> String {
        let outcome = await NearbyLock.perform(showPowerAlert: showPowerAlert)
        return OutcomeCopy.line(for: outcome)
    }
}

struct LockMacIntent: AppIntent {
    static var title: LocalizedStringResource = "锁定 Mac mini"
    static var description = IntentDescription("人在 Mac mini 旁边时锁定屏幕。离得远就不会锁。")

    /// Control Center runs this in the background on the Watch. Do not open the iPhone.
    static var supportedModes: IntentModes { [.background] }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = await WatchLockActions.lockNearby(showPowerAlert: false)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}
