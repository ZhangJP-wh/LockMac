import AppKit
import Combine
import Foundation

@MainActor
final class MacAppModel: ObservableObject {
    static let shared = MacAppModel()

    @Published var snapshot: MacIdentitySnapshot?
    @Published var probing = true
    @Published var bluetoothOn = false
    @Published var code: String?
    @Published var paired = false
    @Published var preset: ProximityPreset
    @Published var trusted = false
    @Published var launchAtLogin = false
    @Published var launchNeedsApproval = false
    @Published var lastResult = ""
    @Published var copiedHint = ""

    private let peripheral = MacPeripheral()

    private init() {
        preset = PresetStore.load()
        paired = MacSecretStore.load() != nil
        trusted = LockScreenAction.isTrusted()
        launchAtLogin = LaunchAtLogin.isEnabled
        launchNeedsApproval = LaunchAtLogin.needsApproval
        peripheral.onEvent = { [weak self] event in
            Task { @MainActor in
                self?.apply(event)
            }
        }
        peripheral.start()
        Task.detached { [weak self] in
            let snapshot = MacIdentityProbe.snapshot()
            await MainActor.run {
                guard let self else { return }
                self.snapshot = snapshot
                self.probing = false
                self.peripheral.updateMachine(
                    allowed: snapshot.decision == .allow,
                    name: snapshot.computerName
                )
            }
        }
    }

    var computerName: String { snapshot?.computerName ?? Copy.checkingMac }
    var modelLine: String {
        guard let snapshot else { return "" }
        if let marketing = snapshot.marketingName, !marketing.isEmpty {
            return "\(marketing) · \(snapshot.modelIdentifier)"
        }
        return snapshot.modelIdentifier
    }

    var menuStatus: String {
        if probing { return Copy.checkingMac }
        if snapshot?.decision == .refuseNotebook { return Copy.refuseNotebook }
        if snapshot?.decision == .refuseOther { return Copy.refuseOther }
        if snapshot?.decision == .unknown { return Copy.unknownMachine }
        if !bluetoothOn { return Copy.bluetoothNotReady }
        if let code { return "配对码 \(spaced(code))" }
        if paired { return Copy.pairedMac }
        return Copy.bluetoothReady
    }

    var distanceHelp: String {
        switch preset {
        case .near: return Copy.nearHelp
        case .room: return Copy.roomHelp
        case .farther: return Copy.farHelp
        }
    }

    func refreshTrust() {
        trusted = LockScreenAction.isTrusted()
    }

    func generateCode() {
        code = peripheral.issueCode()
        copiedHint = ""
    }

    func copyCode() {
        guard let code else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        copiedHint = Copy.codeCopied
    }

    func unpair() {
        peripheral.unpair()
        code = nil
        paired = false
    }

    func setPreset(_ next: ProximityPreset) {
        preset = next
        PresetStore.save(next)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        _ = LaunchAtLogin.setEnabled(enabled)
        launchAtLogin = LaunchAtLogin.isEnabled
        launchNeedsApproval = LaunchAtLogin.needsApproval
    }

    func lockLocally() {
        refreshTrust()
        if !trusted {
            LockScreenAction.promptTrust()
            lastResult = Copy.accessibilityMissing
            return
        }
        LockScreenAction.lock { result in
            Task { @MainActor in
                switch result {
                case .locked:
                    self.lastResult = Copy.localLocked
                case .alreadyLocked:
                    self.lastResult = Copy.alreadyLocked
                case .displayWakeRequested:
                    self.lastResult = Copy.displayWakeRequested
                case .displayWakeFailed:
                    self.lastResult = Copy.displayWakeFailed
                case .needsAccessibility:
                    self.lastResult = Copy.accessibilityMissing
                case .failed:
                    self.lastResult = Copy.denied
                }
                self.trusted = LockScreenAction.isTrusted()
            }
        }
    }

    func openAccessibility() {
        LockScreenAction.promptTrust()
        LockScreenAction.openAccessibilitySettings()
    }

    func spaced(_ code: String) -> String {
        guard code.count == 6 else { return code }
        let index = code.index(code.startIndex, offsetBy: 3)
        return "\(code[..<index]) \(code[index...])"
    }

    private func apply(_ event: MacPeripheralEvent) {
        switch event {
        case .bluetooth(let on):
            bluetoothOn = on
        case .paired(let value):
            paired = value
            if value { code = nil }
        case .message(let text):
            lastResult = text
            paired = MacSecretStore.load() != nil
        }
    }
}
