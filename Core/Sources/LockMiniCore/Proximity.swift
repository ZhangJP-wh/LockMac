import Foundation

/// Coarse Bluetooth distance buckets. These are not Apple's Auto Unlock range.
public enum ProximityPreset: UInt8, Equatable, Hashable, Sendable, CaseIterable {
    /// About an arm's length. RSSI at least -58 dBm.
    case near = 0
    /// About the same desk, roughly one or two meters. Default.
    case room = 1
    /// A bit farther, still the same small room.
    case farther = 2

    public var minimumRSSI: Int {
        switch self {
        case .near: return -58
        case .room: return -70
        case .farther: return -82
        }
    }

    /// Pairing must happen while the phone or Watch can see the code on the Mac.
    public static let pairingMinimumRSSI = -85
}

public enum RSSIDecision: Equatable, Sendable {
    case nearby
    case tooFar
    case unknown
}

public func decideProximity(rssi: Int, minimumRSSI: Int) -> RSSIDecision {
    // 127 means Core Bluetooth has no RSSI. Values above 20 are not a real reading.
    if rssi == 127 || rssi < -120 || rssi > 20 {
        return .unknown
    }
    if rssi >= minimumRSSI {
        return .nearby
    }
    return .tooFar
}
