import CoreBluetooth
import Foundation

enum ClientOutcome: Equatable {
    case locked(peripheralID: String)
    case alreadyLocked(peripheralID: String)
    case displayWakeRequested(peripheralID: String)
    case displayStatus(asleep: Bool)
    case paired(token: Data, macName: String, peripheralID: String)
    case tooFar(rssi: Int)
    case bluetoothOff
    case bluetoothUnauthorized
    case bluetoothUnsupported
    case notFound
    case timedOut
    case notPaired
    case busy
    case rejected(LockWireError)
}

/// Finds the Mac mini over Bluetooth and sends one short command.
/// Bluetooth does not go through Wi-Fi, so a VPN on the Mac does not carry this traffic.
final class LockMiniClient: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = LockMiniClient()

    private let queue = DispatchQueue(label: "wh.zhangjp.lockmini.ble")
    private var central: CBCentralManager?
    private var operation: Operation?
    private var disconnecting: CBPeripheral?

    func pair(code: String, showPowerAlert: Bool = true) async -> ClientOutcome {
        await run(.pair(code), showPowerAlert: showPowerAlert)
    }

    func lock(token: Data, showPowerAlert: Bool = true, wakeIfLocked: Bool = false) async -> ClientOutcome {
        await run(.lock(token, wakeIfLocked: wakeIfLocked), showPowerAlert: showPowerAlert)
    }

    func screen(token: Data, peripheralID: String, perform: Bool) async -> ClientOutcome {
        await run(.screen(token, perform: perform), showPowerAlert: perform, peripheralID: UUID(uuidString: peripheralID))
    }

    private func run(_ kind: Kind, showPowerAlert: Bool, peripheralID: UUID? = nil) async -> ClientOutcome {
        await withCheckedContinuation { continuation in
            queue.async {
                guard self.operation == nil else {
                    continuation.resume(returning: .busy)
                    return
                }
                let operation = Operation(kind: kind, targetID: peripheralID, continuation: continuation)
                self.operation = operation
                let timer = DispatchSource.makeTimerSource(queue: self.queue)
                timer.schedule(deadline: .now() + 10)
                timer.setEventHandler { [weak self] in
                    self?.finish(.timedOut)
                }
                operation.timer = timer
                timer.resume()
                self.ensureCentral(showPowerAlert: showPowerAlert)
                self.observePower()
            }
        }
    }

    private func ensureCentral(showPowerAlert: Bool) {
        if central == nil {
            central = CBCentralManager(
                delegate: self,
                queue: queue,
                options: [CBCentralManagerOptionShowPowerAlertKey: showPowerAlert]
            )
        }
    }

    private func observePower() {
        guard let central else { return }
        switch central.state {
        case .poweredOn:
            beginScan()
        case .poweredOff:
            finish(.bluetoothOff)
        case .unauthorized:
            finish(.bluetoothUnauthorized)
        case .unsupported:
            finish(.bluetoothUnsupported)
        case .resetting, .unknown:
            break
        @unknown default:
            break
        }
    }

    private func beginScan() {
        guard disconnecting == nil, let operation, !operation.didScan else { return }
        operation.didScan = true
        central?.scanForPeripherals(
            withServices: [LockMiniUUIDs.service],
            options: nil
        )
    }

    private func finish(_ outcome: ClientOutcome) {
        guard let operation else { return }
        self.operation = nil
        operation.timer?.cancel()
        central?.stopScan()
        if let peripheral = operation.peripheral, peripheral.state != .disconnected {
            disconnecting = peripheral
            central?.cancelPeripheralConnection(peripheral)
        }
        operation.resume(outcome)
    }

    private func readyToRange() {
        guard let operation, let peripheral = operation.peripheral else { return }
        guard operation.info != nil, operation.notifyReady, !operation.didReadRSSI else { return }
        operation.didReadRSSI = true
        peripheral.readRSSI()
    }

    private func sendAfterRanging(rssi: Int) {
        guard let operation, let peripheral = operation.peripheral, let command = operation.commandChar else {
            finish(.notFound)
            return
        }
        guard let info = operation.info else {
            finish(.notFound)
            return
        }
        guard info.machineAllowed else {
            finish(.rejected(.notAllowedMachine))
            return
        }

        let minimum: Int
        switch operation.kind {
        case .pair:
            minimum = ProximityPreset.pairingMinimumRSSI
        case .lock(_, let wakeIfLocked):
            guard info.paired else {
                finish(.notPaired)
                return
            }
            guard info.accessibilityGranted || (wakeIfLocked && info.supportsDisplayWake) else {
                finish(.rejected(.needsAccessibility))
                return
            }
            minimum = info.preset.minimumRSSI
        case .screen:
            guard info.paired else {
                finish(.notPaired)
                return
            }
            guard info.supportsScreenControl else {
                finish(.rejected(.needsMacUpdate))
                return
            }
            minimum = info.preset.minimumRSSI
        }

        switch decideProximity(rssi: rssi, minimumRSSI: minimum) {
        case .nearby:
            break
        case .tooFar, .unknown:
            finish(.tooFar(rssi: rssi))
            return
        }

        let payload: Data?
        switch operation.kind {
        case .pair(let code):
            payload = Wire.encodeCommand(.pair(code: code))
        case .lock(let token, let wakeIfLocked):
            payload = Wire.encodeCommand(.lock(
                token: token, nonce: info.nonce, rssi: rssi,
                wakeIfLocked: wakeIfLocked && info.supportsDisplayWake
            ))
        case .screen(let token, let perform):
            payload = Wire.encodeCommand(.screen(token: token, nonce: info.nonce, rssi: rssi, perform: perform))
        }
        guard let payload else {
            finish(.rejected(.malformed))
            return
        }
        peripheral.writeValue(payload, for: command, type: .withResponse)
    }

    // MARK: Central

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state != .poweredOn { disconnecting = nil }
        observePower()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard let operation, operation.peripheral == nil, disconnecting == nil,
              operation.targetID == nil || operation.targetID == peripheral.identifier else { return }
        let rssi = RSSI.intValue
        if rssi != 127 && rssi < -95 {
            return
        }
        operation.peripheral = peripheral
        operation.advertisedRSSI = rssi
        peripheral.delegate = self
        central.stopScan()
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard operation?.peripheral === peripheral else { return }
        peripheral.discoverServices([LockMiniUUIDs.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if clearDisconnecting(peripheral) { return }
        guard operation?.peripheral === peripheral else { return }
        finish(.notFound)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if clearDisconnecting(peripheral) { return }
        guard operation?.peripheral === peripheral else { return }
        finish(.timedOut)
    }

    private func clearDisconnecting(_ peripheral: CBPeripheral) -> Bool {
        guard disconnecting === peripheral else { return false }
        disconnecting = nil
        observePower()
        return true
    }

    // MARK: Peripheral

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard operation?.peripheral === peripheral else { return }
        guard error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == LockMiniUUIDs.service }) else {
            finish(.notFound)
            return
        }
        peripheral.discoverCharacteristics(
            [LockMiniUUIDs.command, LockMiniUUIDs.info],
            for: service
        )
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard operation?.peripheral === peripheral else { return }
        guard error == nil,
              let operation,
              let command = service.characteristics?.first(where: { $0.uuid == LockMiniUUIDs.command }),
              let info = service.characteristics?.first(where: { $0.uuid == LockMiniUUIDs.info }) else {
            finish(.notFound)
            return
        }
        operation.commandChar = command
        operation.infoChar = info
        peripheral.setNotifyValue(true, for: command)
        peripheral.readValue(for: info)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard operation?.peripheral === peripheral else { return }
        operation?.notifyReady = (error == nil && characteristic.isNotifying)
        if error != nil {
            finish(.notFound)
            return
        }
        readyToRange()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard operation?.peripheral === peripheral else { return }
        if characteristic.uuid == LockMiniUUIDs.info {
            guard error == nil, let value = characteristic.value, let info = Wire.decodeInfo(value) else {
                finish(.rejected(.malformed))
                return
            }
            operation?.info = info
            readyToRange()
            return
        }
        // An empty notification can arrive when subscribe completes, before the Mac replies.
        guard error == nil, let value = characteristic.value, !value.isEmpty else { return }
        guard let response = Wire.decodeResponse(value), let operation else {
            return
        }
        let id = peripheral.identifier.uuidString
        switch response {
        case .pairOK(let token, _):
            finish(.paired(token: token, macName: operation.info?.name ?? "", peripheralID: id))
        case .locked:
            finish(.locked(peripheralID: id))
        case .alreadyLocked:
            finish(.alreadyLocked(peripheralID: id))
        case .displayWakeRequested:
            finish(.displayWakeRequested(peripheralID: id))
        case .displayStatus(let asleep):
            finish(.displayStatus(asleep: asleep))
        case .error(let error):
            finish(.rejected(error))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard operation?.peripheral === peripheral else { return }
        if error != nil {
            let fallback = operation?.advertisedRSSI ?? 127
            sendAfterRanging(rssi: fallback)
            return
        }
        sendAfterRanging(rssi: RSSI.intValue)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard operation?.peripheral === peripheral else { return }
        if error != nil {
            finish(.timedOut)
        }
    }

    private enum Kind {
        case pair(String)
        case lock(Data, wakeIfLocked: Bool)
        case screen(Data, perform: Bool)
    }

    private final class Operation {
        let kind: Kind
        let targetID: UUID?
        private let continuation: CheckedContinuation<ClientOutcome, Never>
        private var resumed = false
        var timer: DispatchSourceTimer?
        var peripheral: CBPeripheral?
        var commandChar: CBCharacteristic?
        var infoChar: CBCharacteristic?
        var info: InfoPayload?
        var advertisedRSSI: Int = 127
        var didScan = false
        var notifyReady = false
        var didReadRSSI = false

        init(kind: Kind, targetID: UUID?, continuation: CheckedContinuation<ClientOutcome, Never>) {
            self.kind = kind
            self.targetID = targetID
            self.continuation = continuation
        }

        func resume(_ outcome: ClientOutcome) {
            guard !resumed else { return }
            resumed = true
            continuation.resume(returning: outcome)
        }
    }
}

enum LockMiniUUIDs {
    static let service = CBUUID(string: LockMiniIDs.service)
    static let command = CBUUID(string: LockMiniIDs.command)
    static let info = CBUUID(string: LockMiniIDs.info)
}
