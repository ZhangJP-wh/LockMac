import Foundation

enum OutcomeCopy {
    static func line(for outcome: ClientOutcome) -> String {
        switch outcome {
        case .locked(_):
            return Copy.lockedOK
        case .displayStatus(let asleep):
            return asleep ? Copy.phoneDisplayAsleep : Copy.phoneDisplayAwake
        case .displayWakeRequested:
            return Copy.displayWakeRequested
        case .alreadyLocked(_):
            return Copy.alreadyLocked
        case .paired(_, _, _):
            return Copy.pairedOK
        case .tooFar(let rssi):
            if rssi == 127 || rssi < -120 || rssi > 20 {
                return Copy.unknownRange
            }
            return Copy.tooFar
        case .bluetoothOff:
            return Copy.bluetoothOff
        case .bluetoothUnauthorized:
            return Copy.bluetoothDenied
        case .bluetoothUnsupported:
            return Copy.bluetoothUnsupported
        case .notFound:
            return Copy.notFound
        case .timedOut:
            return Copy.timedOut
        case .notPaired:
            return Copy.needPair
        case .busy:
            return Copy.busy
        case .rejected(let error):
            return line(for: error)
        }
    }

    static func line(for error: LockWireError) -> String {
        switch error {
        case .badCode:
            return Copy.badCode
        case .badToken:
            return Copy.badToken
        case .badNonce:
            return Copy.timedOut
        case .notAllowedMachine:
            return Copy.notMini
        case .needsAccessibility:
            return Copy.needsAccessibility
        case .notPaired:
            return Copy.needPair
        case .expiredCode:
            return Copy.expiredCode
        case .malformed:
            return Copy.denied
        case .busy:
            return Copy.busy
        case .needsMacUpdate:
            return Copy.phoneNeedsMacUpdate
        case .displayWakeFailed:
            return Copy.displayWakeFailed
        case .tooFar:
            return Copy.tooFar
        }
    }
}
