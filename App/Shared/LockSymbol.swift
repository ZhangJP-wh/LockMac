import Foundation

/// Icon used for the Watch control, the menu bar, and in-app artwork.
///
/// `lock.display` is the SF Symbol of a display with a lock (SF Symbols 5 and later,
/// macOS 14 / watchOS 10 and later). It is the symbol that matches the macOS
/// System Settings sidebar artwork for Lock Screen. On macOS 27 that pane is
/// called「锁屏」; on macOS 26 and earlier it is called「锁定屏幕」.
/// The apps reference this name through the SF Symbols API. They do not ship
/// Apple's bitmap assets.
enum LockSymbol {
    static let name = "lock.display"
}
