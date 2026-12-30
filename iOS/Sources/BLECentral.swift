import Foundation
import CoreBluetooth

// Automatic background BLE central paired with the existing 32-byte QR secret.
// Keeps Mac <-> iPhone reachable while iPhone is locked via bluetooth-central.
final class BLECentral: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    let wire: BLEWire
    var onConnectionChanged: (Bool) -> Void = { _ in }
    var onProjectFrame: (Data, Data) -> Void = { _, _ in } // (payload 321B, nonce 12B)

    private var manager: CBCentralManager?
    private var peer: CBPeripheral?
    private var challenge: CBCharacteristic?
    private var input: CBCharacteristic?
    private var notice: CBCharacteristic?
    private var authenticated = false
    private var binding: Data?
    private var parts = BLEParts()
    private var ended = false
    private var retryScheduled = false

    var ready: Bool { authenticated && !ended }

    init(wire: BLEWire) {
        self.wire = wire
        super.init()
    }

    func start() {
        guard manager == nil, !ended else { return }
        manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    func stop() {
        ended = true
        let wasReady = authenticated
        authenticated = false
        binding = nil
        if let peer { manager?.cancelPeripheralConnection(peer) }
        manager?.stopScan()
        manager?.delegate = nil
        peer?.delegate = nil
        manager = nil
        peer = nil
        challenge = nil
        input = nil
        notice = nil
        if wasReady { onConnectionChanged(false) }
    }

    private func scanIfNeeded() {
        guard !ended, peer == nil, let manager, manager.state == .poweredOn else { return }
        manager.scanForPeripherals(withServices: [CBUUID(string: BLEWire.service)], options: nil)
    }

    private func scheduleRetry() {
        guard !ended, !retryScheduled else { return }
        retryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            self.retryScheduled = false
            self.scanIfNeeded()
        }
    }

    func sendReady(_ state: UInt8) {
        guard ready, let binding, let peer, let input,
              let frame = wire.readyFrame(state: state, binding: binding) else { return }
        peer.writeValue(frame, for: input, type: .withResponse)
    }

    func sendStatus(nonce: Data, status: UInt8) {
        guard ready, let binding, let peer, let input,
              let frame = wire.ack(nonce: nonce, status: status, binding: binding) else { return }
        peer.writeValue(frame, for: input, type: .withResponse)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard !ended else { return }
        if central.state == .poweredOn {
            scanIfNeeded()
        } else if authenticated {
            authenticated = false
            binding = nil
            onConnectionChanged(false)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard !ended, peer == nil else { return }
        central.stopScan()
        peer = peripheral
        peripheral.delegate = self
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard !ended, peer === peripheral else { return }
        peripheral.discoverServices([CBUUID(string: BLEWire.service)])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard !ended else { return }
        peer?.delegate = nil
        peer = nil
        challenge = nil
        input = nil
        notice = nil
        scheduleRetry()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard !ended else { return }
        let wasReady = authenticated
        authenticated = false
        binding = nil
        peer?.delegate = nil
        peer = nil
        challenge = nil
        input = nil
        notice = nil
        if wasReady { onConnectionChanged(false) }
        scheduleRetry()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard !ended, peer === peripheral, error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == CBUUID(string: BLEWire.service) }) else {
            manager?.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverCharacteristics(
            [CBUUID(string: BLEWire.challenge), CBUUID(string: BLEWire.input), CBUUID(string: BLEWire.notice)],
            for: service
        )
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard !ended, peer === peripheral, error == nil, let chars = service.characteristics else {
            manager?.cancelPeripheralConnection(peripheral)
            return
        }
        challenge = chars.first { $0.uuid == CBUUID(string: BLEWire.challenge) }
        input = chars.first { $0.uuid == CBUUID(string: BLEWire.input) }
        notice = chars.first { $0.uuid == CBUUID(string: BLEWire.notice) }
        guard challenge?.properties.contains(.read) == true,
              input?.properties.contains(.write) == true,
              let notice, notice.properties.contains(.notify),
              peripheral.maximumWriteValueLength(for: .withResponse) >= BLEWire.ackSize else {
            manager?.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.setNotifyValue(true, for: notice)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard !ended, peer === peripheral, characteristic === notice,
              error == nil, characteristic.isNotifying, let challenge else {
            manager?.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.readValue(for: challenge)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard !ended, peer === peripheral, error == nil, let value = characteristic.value else { return }
        if characteristic === challenge, !authenticated {
            guard let response = wire.phoneProof(value), let input else {
                manager?.cancelPeripheralConnection(peripheral)
                return
            }
            binding = value
            peripheral.writeValue(response, for: input, type: .withResponse)
            return
        }
        guard characteristic === notice, authenticated, let binding,
              let frame = parts.add(value, uptime: ProcessInfo.processInfo.systemUptime),
              let opened = wire.open(frame, binding: binding) else { return }
        onProjectFrame(opened.payload, opened.nonce)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard !ended, peer === peripheral, characteristic === input else { return }
        if error != nil {
            if !authenticated { manager?.cancelPeripheralConnection(peripheral) }
            return
        }
        if !authenticated {
            authenticated = true
            onConnectionChanged(true)
        }
    }
}
