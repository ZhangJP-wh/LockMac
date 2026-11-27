import ApplicationServices
import AppKit
import CoreGraphics
import Foundation

enum LockResult: Equatable {
    case locked
    case alreadyLocked
    case needsAccessibility
    case failed
}

/// Asks macOS to lock the screen the same way the Apple menu does.
/// Control–Command–Q is Apple's documented Lock Screen shortcut.
/// This does not type a password and does not change lock settings.
enum LockScreenAction {
    /// kVK_ANSI_Q in Apple's HIToolbox Events.h.
    private static let qKey: CGKeyCode = 0x0C

    static func startObserving() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { _ in
            LockState.shared.markLocked()
        }
        center.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { _ in
            LockState.shared.markUnlocked()
        }
    }

    static func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func promptTrust() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ]
        for item in candidates {
            guard let url = URL(string: item) else { continue }
            if NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    static func lock(completion: @escaping (LockResult) -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        if screenLooksLocked() {
            completion(.alreadyLocked)
            return
        }
        guard isTrusted() else {
            completion(.needsAccessibility)
            return
        }
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: qKey, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: qKey, keyDown: false) else {
            completion(.failed)
            return
        }
        let flags: CGEventFlags = [.maskCommand, .maskControl]
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        // Apple's lock shortcut is in the group that needs a short hold.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.25) {
            up.post(tap: .cghidEventTap)
            DispatchQueue.main.async {
                LockState.shared.markLocked()
                completion(.locked)
            }
        }
    }

    private static func screenLooksLocked() -> Bool {
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow"
        return LockState.shared.isLocked(frontmostIsLoginWindow: frontmost)
    }
}

final class LockState {
    static let shared = LockState()
    private let lock = NSLock()
    private var locked: Bool?

    func markLocked() {
        lock.lock()
        locked = true
        lock.unlock()
    }

    func markUnlocked() {
        lock.lock()
        locked = false
        lock.unlock()
    }

    func isLocked(frontmostIsLoginWindow: Bool) -> Bool {
        lock.lock()
        let known = locked
        lock.unlock()
        return known ?? frontmostIsLoginWindow
    }
}
