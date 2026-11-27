import AppKit
import SwiftUI

@main
struct LockMiniMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup(id: "main") {
            MacRootView()
                .navigationTitle(Text(Copy.appName))
        }
        .defaultSize(width: 480, height: 680)
        MenuBarExtra {
            MacStatusMenu()
        } label: {
            Image(systemName: LockSymbol.name)
                .accessibilityLabel(Text(Copy.appName))
        }
        .menuBarExtraStyle(.menu)
    }
}

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        LockScreenAction.startObserving()
        NSApp.setActivationPolicy(.regular)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { @MainActor in
            MacAppModel.shared.refreshTrust()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
