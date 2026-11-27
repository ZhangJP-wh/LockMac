import AppIntents
import SwiftUI
import WidgetKit

/// The button a person adds in Apple Watch Control Center on watchOS 26.
struct LockMacControl: ControlWidget {
    static let kind = "wh.zhangjp.lockmini.control.lock"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: LockMacIntent()) {
                Label {
                    Text(Copy.controlTitle)
                } icon: {
                    Image(systemName: LockSymbol.name)
                }
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: Copy.controlDisplayName))
        .description(LocalizedStringResource(stringLiteral: Copy.controlDescription))
    }
}

@main
struct LockMiniWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        LockMacControl()
    }
}
