import CoreBluetooth
import Foundation
import os
import Security

enum MacPeripheralEvent {
    case bluetooth(Bool)
    case paired(Bool)
    case message(String)
}

/// Advertises a small Bluetooth service and locks the screen only after a valid request.
final class MacPeripheral: NSObject, CBPeripheralManagerDelegate {
    var onEvent: ((MacPeripheralEvent) -> Void)?

    private let queue = DispatchQueue(label: "wh.zhangjp.lockmini.peripheral")
    private var manager: CBPeripheralManager?
    private var command: CBMutableCharacteristic?
    private var info: CBMutableCharacteristic?
    private var serviceAdded = false
    private var machineAllowed = false
    private var computerName = "Mac mini"
    private var challenges: [UUID: NonceWindow] = [:]
    private var partial: [UUID: Data] = [:]
    private var pending: (Data, CBCentral)?
    private var actionInProgress = false
    private let pairing = PairingSession()
    private let log = Logger(subsystem: "wh.zhangjp.lockmini", category: "peripheral")

    func start() {
        queue.async {
            guard self.manager == nil else { return }
            self.manager = CBPeripheralManager(
                delegate: self,
                queue: self.queue,
                options: [CBPeripheralManagerOptionShowPowerAlertKey: true]
            )
        }
    }

    func updateMachine(allowed: Bool, name: String) {
        queue.async {
            self.machineAllowed = allowed
            self.computerName = name
            self.refreshAdvertising()
        }
    }

    func issueCode() -> String? {
        pairing.issue()
    }

    func currentCode() -> String? {
        pairing.current()
    }

    func clearCode() {
        pairing.clear()
    }

    func unpair() {
        MacSecretStore.delete()
        pairing.clear()
        emit(.paired(false))
        emit(.message("已解除配对"))
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let on = peripheral.state == .poweredOn
        emit(.bluetooth(on))
        guard on else { return }
        if !serviceAdded {
            let command = CBMutableCharacteristic(
                type: LockMiniUUIDs.command,
                properties: [.write, .indicate],
                value: nil,
                permissions: [.writeable]
            )
            let info = CBMutableCharacteristic(
                type: LockMiniUUIDs.info,
                properties: [.read],
                value: nil,
                permissions: [.readable]
            )
            let service = CBMutableService(type: LockMiniUUIDs.service, primary: true)
            service.characteristics = [command, info]
            self.command = command
            self.info = info
            peripheral.add(service)
            serviceAdded = true
        } else {
            refreshAdvertising()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            log.error("service add failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        refreshAdvertising()
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard request.characteristic.uuid == LockMiniUUIDs.info else {
            peripheral.respond(to: request, withResult: .attributeNotFound)
            return
        }
        let id = request.central.identifier
        let now = Date()
        if request.offset == 0 {
            challenges = challenges.filter { $0.value.isValid(at: now) }
            guard let value = randomBytes(LockMiniIDs.nonceLength) else {
                challenges[id] = nil
                peripheral.respond(to: request, withResult: .unlikelyError)
                return
            }
            challenges[id] = NonceWindow(value: value, issuedAt: now)
        }
        guard let challenge = challenges[id], challenge.isValid(at: now) else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        let payload = currentInfo(nonce: challenge.value)
        guard request.offset <= payload.count else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = payload.subdata(in: request.offset..<payload.count)
        peripheral.respond(to: request, withResult: .success)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            guard request.characteristic.uuid == LockMiniUUIDs.command else {
                peripheral.respond(to: request, withResult: .attributeNotFound)
                continue
            }
            let result = accept(request)
            peripheral.respond(to: request, withResult: result)
        }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        guard let pending, let command else { return }
        self.pending = nil
        if !peripheral.updateValue(pending.0, for: command, onSubscribedCentrals: [pending.1]) {
            self.pending = pending
        }
    }

    private func refreshAdvertising() {
        guard let manager, manager.state == .poweredOn else { return }
        if machineAllowed {
            if !manager.isAdvertising {
                manager.startAdvertising([
                    CBAdvertisementDataServiceUUIDsKey: [LockMiniUUIDs.service],
                    CBAdvertisementDataLocalNameKey: "LockMini"
                ])
            }
        } else if manager.isAdvertising {
            manager.stopAdvertising()
        }
    }

    private func accept(_ request: CBATTRequest) -> CBATTError.Code {
        let id = request.central.identifier
        let chunk = request.value ?? Data()
        var buffer = partial[id] ?? Data()
        if request.offset == 0 {
            buffer = chunk
        } else if request.offset == buffer.count {
            buffer.append(chunk)
        } else {
            return .invalidOffset
        }
        guard let opcode = buffer.first else {
            partial[id] = buffer
            return .success
        }
        let needed: Int
        switch opcode {
        case 0x01: needed = 7
        case 0x02, 0x03, 0x04, 0x05: needed = 1 + LockMiniIDs.tokenLength + LockMiniIDs.nonceLength + 1
        default:
            partial[id] = nil
            reply(.error(.malformed), to: request.central)
            return .success
        }
        guard buffer.count >= needed else {
            partial[id] = buffer
            return .success
        }
        partial[id] = nil
        handle(buffer.prefix(needed), from: request.central)
        return .success
    }

    private func handle(_ data: Data, from central: CBCentral) {
        guard machineAllowed else {
            reply(.error(.notAllowedMachine), to: central)
            return
        }
        guard let command = Wire.decodeCommand(data) else {
            reply(.error(.malformed), to: central)
            return
        }
        switch command {
        case .pair(let code):
            handlePair(code, from: central)
        case .lock(let token, let nonce, let rssi, let wakeIfLocked):
            guard authorize(token: token, nonce: nonce, rssi: rssi, from: central) else { return }
            performAction(from: central, busyError: wakeIfLocked ? .busy : .malformed) { completion in
                LockScreenAction.lock(wakeIfLocked: wakeIfLocked, completion: completion)
            }
        case .screen(let token, let nonce, let rssi, let perform):
            guard authorize(token: token, nonce: nonce, rssi: rssi, from: central) else { return }
            if perform {
                performAction(from: central, busyError: .busy, LockScreenAction.controlDisplay)
            } else {
                reply(.displayStatus(asleep: LockScreenAction.displayIsAsleep), to: central)
            }
        }
    }

    private func handlePair(_ code: String, from central: CBCentral) {
        switch pairing.match(code) {
        case .missing:
            reply(.error(.badCode), to: central)
        case .expired:
            reply(.error(.expiredCode), to: central)
        case .mismatch:
            reply(.error(.badCode), to: central)
        case .accepted:
            guard let token = randomBytes(LockMiniIDs.tokenLength) else {
                reply(.error(.malformed), to: central)
                return
            }
            MacSecretStore.save(token)
            emit(.paired(true))
            emit(.message(Copy.pairedMac))
            reply(.pairOK(token: token, preset: PresetStore.load()), to: central)
            log.info("paired a nearby watch or phone")
        }
    }

    private func authorize(token: Data, nonce: Data, rssi: Int, from central: CBCentral) -> Bool {
        guard let saved = MacSecretStore.load(), Wire.tokensMatch(saved, token) else {
            reply(.error(.badToken), to: central)
            return false
        }
        let id = central.identifier
        guard let challenge = challenges[id], challenge.accepts(nonce, now: Date()) else {
            reply(.error(.badNonce), to: central)
            return false
        }
        challenges[id] = nil
        let preset = PresetStore.load()
        guard decideProximity(rssi: rssi, minimumRSSI: preset.minimumRSSI) == .nearby else {
            reply(.error(.tooFar), to: central)
            return false
        }
        return true
    }

    private func performAction(
        from central: CBCentral,
        busyError: LockWireError,
        _ action: @escaping (@escaping (LockResult) -> Void) -> Void
    ) {
        guard !actionInProgress else {
            reply(.error(busyError), to: central)
            return
        }
        actionInProgress = true
        DispatchQueue.main.async {
            action { result in
                self.queue.async {
                    self.actionInProgress = false
                    switch result {
                    case .locked:
                        self.reply(.locked, to: central)
                        self.emit(.message(Copy.lockedOK))
                        self.log.info("locked the screen")
                    case .alreadyLocked:
                        self.reply(.alreadyLocked, to: central)
                        self.emit(.message(Copy.alreadyLocked))
                    case .displayWakeRequested:
                        self.reply(.displayWakeRequested, to: central)
                        self.emit(.message(Copy.displayWakeRequested))
                    case .displayWakeFailed:
                        self.reply(.error(.displayWakeFailed), to: central)
                        self.emit(.message(Copy.displayWakeFailed))
                    case .needsAccessibility:
                        self.reply(.error(.needsAccessibility), to: central)
                        self.emit(.message(Copy.needsAccessibility))
                    case .failed:
                        self.reply(.error(.malformed), to: central)
                        self.emit(.message(Copy.denied))
                    }
                }
            }
        }
    }

    private func currentInfo(nonce: Data) -> Data {
        let payload = InfoPayload(
            paired: MacSecretStore.load() != nil,
            accessibilityGranted: LockScreenAction.isTrusted(),
            machineAllowed: machineAllowed,
            preset: PresetStore.load(),
            nonce: nonce,
            name: computerName,
            supportsDisplayWake: true,
            supportsScreenControl: true
        )
        return Wire.encodeInfo(payload) ?? Data([LockMiniIDs.infoVersion])
    }

    private func reply(_ response: Response, to central: CBCentral) {
        guard let command, let manager else { return }
        let data = Wire.encodeResponse(response)
        if !manager.updateValue(data, for: command, onSubscribedCentrals: [central]) {
            pending = (data, central)
        }
    }

    private func emit(_ event: MacPeripheralEvent) {
        DispatchQueue.main.async { [weak self] in
            self?.onEvent?(event)
        }
    }

    private func randomBytes(_ count: Int) -> Data? {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, count, buffer.baseAddress!)
        }
        return status == errSecSuccess ? data : nil
    }
}

private enum LockMiniUUIDs {
    static let service = CBUUID(string: LockMiniIDs.service)
    static let command = CBUUID(string: LockMiniIDs.command)
    static let info = CBUUID(string: LockMiniIDs.info)
}
