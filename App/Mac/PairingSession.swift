import Foundation
import Security

/// One-time 6-digit code shown on the Mac. It is kept in memory and expires in 10 minutes.
final class PairingSession {
    private let lock = NSLock()
    private var code: String?
    private var expires = Date.distantPast
    let lifetime: TimeInterval = 600

    func current(now: Date = Date()) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let code, now <= expires else { return nil }
        return code
    }

    func issue(now: Date = Date()) -> String? {
        guard let next = Self.randomCode() else { return nil }
        lock.lock()
        code = next
        expires = now.addingTimeInterval(lifetime)
        lock.unlock()
        return next
    }

    func clear() {
        lock.lock()
        code = nil
        lock.unlock()
    }

    enum Match {
        case accepted
        case mismatch
        case expired
        case missing
    }

    func match(_ input: String, now: Date = Date()) -> Match {
        lock.lock()
        defer { lock.unlock() }
        guard let code else { return .missing }
        if now > expires {
            self.code = nil
            return .expired
        }
        let ok = Wire.isSixDigits(input) && Wire.tokensMatch(Data(input.utf8), Data(code.utf8))
        guard ok else { return .mismatch }
        self.code = nil
        return .accepted
    }

    private static func randomCode() -> String? {
        var digits = ""
        while digits.count < 6 {
            var byte: UInt8 = 0
            guard SecRandomCopyBytes(kSecRandomDefault, 1, &byte) == errSecSuccess else { return nil }
            if byte < 250 {
                digits.append(String(byte % 10))
            }
        }
        return digits
    }
}
