import Foundation

/// Bluetooth message layout shared by the Mac mini and the Watch.
/// Payloads stay small and contain a pairing token only. They never contain a login password.
public enum LockMiniIDs {
    public static let service = "8C1B6A40-7E2D-4B5F-9A31-6D0E5F2A11C0"
    public static let command = "8C1B6A40-7E2D-4B5F-9A31-6D0E5F2A11C1"
    public static let info = "8C1B6A40-7E2D-4B5F-9A31-6D0E5F2A11C2"
    public static let tokenLength = 32
    public static let nonceLength = 8
    public static let infoVersion: UInt8 = 1
}

public enum LockWireError: UInt8, Equatable, Sendable, CaseIterable {
    case badCode = 1
    case badToken = 2
    case badNonce = 3
    case notAllowedMachine = 4
    case needsAccessibility = 5
    case notPaired = 6
    case expiredCode = 7
    case malformed = 8
    case tooFar = 9
    case busy = 10
    case displayWakeFailed = 11
    case needsMacUpdate = 12
}

public struct InfoPayload: Equatable, Sendable {
    public var paired: Bool
    public var accessibilityGranted: Bool
    public var machineAllowed: Bool
    public var supportsDisplayWake: Bool
    public var supportsScreenControl: Bool
    public var preset: ProximityPreset
    public var nonce: Data
    public var name: String

    public init(
        paired: Bool,
        accessibilityGranted: Bool,
        machineAllowed: Bool,
        preset: ProximityPreset,
        nonce: Data,
        name: String,
        supportsDisplayWake: Bool = false,
        supportsScreenControl: Bool = false
    ) {
        self.paired = paired
        self.accessibilityGranted = accessibilityGranted
        self.machineAllowed = machineAllowed
        self.supportsDisplayWake = supportsDisplayWake
        self.supportsScreenControl = supportsScreenControl
        self.preset = preset
        self.nonce = nonce
        self.name = name
    }
}

public enum Command: Equatable, Sendable {
    case pair(code: String)
    case lock(token: Data, nonce: Data, rssi: Int, wakeIfLocked: Bool = false)
    case screen(token: Data, nonce: Data, rssi: Int, perform: Bool)
}

public enum Response: Equatable, Sendable {
    case pairOK(token: Data, preset: ProximityPreset)
    case locked
    case alreadyLocked
    case displayWakeRequested
    case displayStatus(asleep: Bool)
    case error(LockWireError)
}

public enum Wire {
    public static func encodeInfo(_ info: InfoPayload) -> Data? {
        guard info.nonce.count == LockMiniIDs.nonceLength else { return nil }
        var flags: UInt8 = 0
        if info.paired { flags |= 1 << 0 }
        if info.accessibilityGranted { flags |= 1 << 1 }
        if info.machineAllowed { flags |= 1 << 2 }
        if info.supportsDisplayWake { flags |= 1 << 3 }
        if info.supportsScreenControl { flags |= 1 << 4 }
        var data = Data([
            LockMiniIDs.infoVersion,
            flags,
            info.preset.rawValue
        ])
        data.append(info.nonce)
        data.append(truncatedName(info.name))
        return data
    }

    public static func decodeInfo(_ data: Data) -> InfoPayload? {
        guard data.count >= 3 + LockMiniIDs.nonceLength else { return nil }
        guard data[0] == LockMiniIDs.infoVersion else { return nil }
        guard let preset = ProximityPreset(rawValue: data[2]) else { return nil }
        let nonce = data.subdata(in: 3..<(3 + LockMiniIDs.nonceLength))
        let nameData = data.subdata(in: (3 + LockMiniIDs.nonceLength)..<data.count)
        guard let name = String(data: nameData, encoding: .utf8) else { return nil }
        let flags = data[1]
        return InfoPayload(
            paired: flags & (1 << 0) != 0,
            accessibilityGranted: flags & (1 << 1) != 0,
            machineAllowed: flags & (1 << 2) != 0,
            preset: preset,
            nonce: nonce,
            name: name,
            supportsDisplayWake: flags & (1 << 3) != 0,
            supportsScreenControl: flags & (1 << 4) != 0
        )
    }

    public static func encodeCommand(_ command: Command) -> Data? {
        switch command {
        case .pair(let code):
            guard isSixDigits(code) else { return nil }
            var data = Data([0x01])
            data.append(contentsOf: code.utf8)
            return data
        case .lock(let token, let nonce, let rssi, let wakeIfLocked):
            return encodeAuthenticated(opcode: wakeIfLocked ? 0x03 : 0x02, token: token, nonce: nonce, rssi: rssi)
        case .screen(let token, let nonce, let rssi, let perform):
            return encodeAuthenticated(opcode: perform ? 0x05 : 0x04, token: token, nonce: nonce, rssi: rssi)
        }
    }

    private static func encodeAuthenticated(opcode: UInt8, token: Data, nonce: Data, rssi: Int) -> Data? {
        guard token.count == LockMiniIDs.tokenLength, nonce.count == LockMiniIDs.nonceLength else { return nil }
        var data = Data([opcode])
        data.append(token)
        data.append(nonce)
        data.append(UInt8(bitPattern: Int8(clamping: rssi)))
        return data
    }

    public static func decodeCommand(_ data: Data) -> Command? {
        guard let first = data.first else { return nil }
        switch first {
        case 0x01:
            guard data.count == 7 else { return nil }
            let code = String(data: data.subdata(in: 1..<7), encoding: .utf8) ?? ""
            guard isSixDigits(code) else { return nil }
            return .pair(code: code)
        case 0x02, 0x03, 0x04, 0x05:
            guard data.count == 1 + LockMiniIDs.tokenLength + LockMiniIDs.nonceLength + 1 else { return nil }
            let tokenEnd = 1 + LockMiniIDs.tokenLength
            let nonceEnd = tokenEnd + LockMiniIDs.nonceLength
            let token = data.subdata(in: 1..<tokenEnd)
            let nonce = data.subdata(in: tokenEnd..<nonceEnd)
            let rssi = Int(Int8(bitPattern: data[nonceEnd]))
            if first >= 0x04 {
                return .screen(token: token, nonce: nonce, rssi: rssi, perform: first == 0x05)
            }
            return .lock(token: token, nonce: nonce, rssi: rssi, wakeIfLocked: first == 0x03)
        default:
            return nil
        }
    }

    public static func encodeResponse(_ response: Response) -> Data {
        switch response {
        case .pairOK(let token, let preset):
            precondition(token.count == LockMiniIDs.tokenLength)
            var data = Data([0x81])
            data.append(token)
            data.append(preset.rawValue)
            return data
        case .locked:
            return Data([0x82])
        case .alreadyLocked:
            return Data([0x83])
        case .displayWakeRequested:
            return Data([0x84])
        case .displayStatus(let asleep):
            return Data([0x85, asleep ? 1 : 0])
        case .error(let error):
            return Data([0x8F, error.rawValue])
        }
    }

    public static func decodeResponse(_ data: Data) -> Response? {
        guard let first = data.first else { return nil }
        switch first {
        case 0x81:
            guard data.count == 1 + LockMiniIDs.tokenLength + 1 else { return nil }
            let token = data.subdata(in: 1..<(1 + LockMiniIDs.tokenLength))
            guard let preset = ProximityPreset(rawValue: data[data.count - 1]) else { return nil }
            return .pairOK(token: token, preset: preset)
        case 0x82:
            guard data.count == 1 else { return nil }
            return .locked
        case 0x83:
            guard data.count == 1 else { return nil }
            return .alreadyLocked
        case 0x84:
            guard data.count == 1 else { return nil }
            return .displayWakeRequested
        case 0x85:
            guard data.count == 2, data[1] <= 1 else { return nil }
            return .displayStatus(asleep: data[1] == 1)
        case 0x8F:
            guard data.count == 2, let error = LockWireError(rawValue: data[1]) else { return nil }
            return .error(error)
        default:
            return nil
        }
    }

    /// Same-length compare that does not stop at the first different byte.
    public static func tokensMatch(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(lhs, rhs) {
            diff |= a ^ b
        }
        return diff == 0
    }

    public static func isSixDigits(_ code: String) -> Bool {
        guard code.count == 6 else { return false }
        return code.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    private static func truncatedName(_ name: String) -> Data {
        let maxCount = 80
        var data = Data(name.utf8)
        if data.count <= maxCount { return data }
        data = data.prefix(maxCount)
        while !data.isEmpty, String(data: data, encoding: .utf8) == nil {
            data.removeLast()
        }
        return data
    }
}

public struct NonceWindow: Equatable, Sendable {
    public private(set) var value: Data
    public private(set) var issuedAt: Date
    public let lifetime: TimeInterval

    public init(value: Data, issuedAt: Date, lifetime: TimeInterval = 30) {
        self.value = value
        self.issuedAt = issuedAt
        self.lifetime = lifetime
    }

    public func isValid(at now: Date) -> Bool {
        let age = now.timeIntervalSince(issuedAt)
        return age >= 0 && age <= lifetime
    }

    public func accepts(_ presented: Data, now: Date) -> Bool {
        guard presented.count == LockMiniIDs.nonceLength, isValid(at: now) else { return false }
        return Wire.tokensMatch(presented, value)
    }

    public func rotated(to next: Data, now: Date) -> NonceWindow {
        NonceWindow(value: next, issuedAt: now, lifetime: lifetime)
    }
}
