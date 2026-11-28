import CoreBluetooth
import Foundation

enum ClientOutcome: Equatable {
    case locked(peripheralID: String)
    case alreadyLocked(peripheralID: String)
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

    func pair(code: String, showPowerAlert: Bool = true) async -> ClientOutcome {
        await run(.pair(code), showPowerAlert: showPowerAlert)
    }

    func lock(token: Data, showPowerAlert: Bool = true) async -> ClientOutcome {
        await run(.lock(token), showPowerAlert: showPowerAlert)
    }

    private func run(_ kind: Kind, showPowerAlert: Bool) async -> ClientOutcome {
        await withCheckedContinuation { continuation in
            queue.async {
                guard self.operation == nil else {
                    continuation.resume(returning: .busy)
                    return
                }
                let operation = Operation(kind: kind, continuation: continuation)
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
        guard let operation, !operation.didScan else { return }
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
        if let peripheral = operation.peripheral {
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
        case .lock:
            guard info.paired else {
                finish(.notPaired)
                return
            }
            guard info.accessibilityGranted else {
                finish(.rejected(.needsAccessibility))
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
        case .lock(let token):
            payload = Wire.encodeCommand(.lock(token: token, nonce: info.nonce, rssi: rssi))
        }
        guard let payload else {
            finish(.rejected(.malformed))
            return
        }
        peripheral.writeValue(payload, for: command, type: .withResponse)
    }

    // MARK: Central

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        observePower()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard let operation, operation.peripheral == nil else { return }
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
        peripheral.discoverServices([LockMiniUUIDs.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        finish(.notFound)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if operation != nil {
            finish(.timedOut)
        }
    }

    // MARK: Peripheral

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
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
        operation?.notifyReady = (error == nil && characteristic.isNotifying)
        if error != nil {
            finish(.notFound)
            return
        }
        readyToRange()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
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
        case .error(let error):
            finish(.rejected(error))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        if error != nil {
            let fallback = operation?.advertisedRSSI ?? 127
            sendAfterRanging(rssi: fallback)
            return
        }
        sendAfterRanging(rssi: RSSI.intValue)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if error != nil {
            finish(.timedOut)
        }
    }

    private enum Kind {
        case pair(String)
        case lock(Data)
    }

    private final class Operation {
        let kind: Kind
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

        init(kind: Kind, continuation: CheckedContinuation<ClientOutcome, Never>) {
            self.kind = kind
            self.continuation = continuation
        }

        func resume(_ outcome: ClientOutcome) {
            guard !resumed else { return }
            resumed = true
            continuation.resume(returning: outcome)
        }
    }
}

/// Locks the one Mac mini saved on this phone or Watch.
/// The Watch control and the iPhone app both call this, then the same Bluetooth command.
enum NearbyLock {
    static func perform(showPowerAlert: Bool) async -> ClientOutcome {
        guard let token = PairingStore.token else { return .notPaired }
        let outcome = await LockMiniClient.shared.lock(token: token, showPowerAlert: showPowerAlert)
        switch outcome {
        case .locked(let id), .alreadyLocked(let id):
            PairingStore.peripheralID = id
        case .rejected(.badToken):
            PairingStore.forget()
        default:
            break
        }
        return outcome
    }
}

enum LockMiniUUIDs {
    static let service = CBUUID(string: LockMiniIDs.service)
    static let command = CBUUID(string: LockMiniIDs.command)
    static let info = CBUUID(string: LockMiniIDs.info)
}
