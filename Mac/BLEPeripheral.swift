import Foundation
import CoreBluetooth

// Automatic background BLE peripheral paired with the existing 32-byte QR secret.
// Keeps locked iPhone reachable via CoreBluetooth (bluetooth-central background mode).
final class BLEPeripheral: NSObject, CBPeripheralManagerDelegate {
    let wire: BLEWire
    var onConnectionChanged: (Bool) -> Void = { _ in }
    var onReadyState: (UInt8) -> Void = { _ in }
    var onStatus: (String, UInt8) -> Void = { _, _ in }
    var onUnavailable: (String) -> Void = { _ in }

    private var manager: CBPeripheralManager?
    private var updates: CBMutableCharacteristic?
    private var serviceAdded = false
    private var readers = [UUID: (Data, Date)]()
    private var subscribers = [UUID: CBCentral]()
    private var approved: CBCentral?
    private var binding: Data?
    private struct Transfer {
        let token: String
        let nonce: Data
        let expires: Int
        let started: TimeInterval
        var chunks: [Data]
        func valid() -> Bool {
            Int(Date().timeIntervalSince1970) < expires &&
            ProcessInfo.processInfo.systemUptime - started < 25
        }
    }
    private var transfers = [Data: Transfer]()
    private var queue = [Data]()
    private var ended = false

    var ready: Bool { approved != nil && !ended }

    init(wire: BLEWire) {
        self.wire = wire
        super.init()
    }

    func start() {
        guard manager == nil, !ended else { return }
        manager = CBPeripheralManager(delegate: self, queue: .main, options: [CBPeripheralManagerOptionShowPowerAlertKey: false])
    }

    func stop() {
        ended = true
        let wasReady = approved != nil
        manager?.stopAdvertising()
        manager?.removeAllServices()
        manager?.delegate = nil
        manager = nil
        updates = nil
        serviceAdded = false
        readers.removeAll()
        subscribers.removeAll()
        approved = nil
        binding = nil
        transfers.values.forEach { if !$0.chunks.isEmpty { onUnavailable($0.token) } }
        transfers.removeAll()
        queue.removeAll()
        if wasReady { onConnectionChanged(false) }
    }

    private func advertiseIfNeeded() {
        guard !ended, serviceAdded, approved == nil, let manager, manager.state == .poweredOn else { return }
        if !manager.isAdvertising {
            manager.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: BLEWire.service)]])
        }
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard !ended else { return }
        guard peripheral.state == .poweredOn else {
            if approved != nil {
                approved = nil
                binding = nil
                transfers.values.forEach { onUnavailable($0.token) }
                transfers.removeAll()
                queue.removeAll()
                onConnectionChanged(false)
            }
            return
        }
        if !serviceAdded {
            let challenge = CBMutableCharacteristic(type: CBUUID(string: BLEWire.challenge), properties: [.read], value: nil, permissions: [.readable])
            let input = CBMutableCharacteristic(type: CBUUID(string: BLEWire.input), properties: [.write], value: nil, permissions: [.writeable])
            let notice = CBMutableCharacteristic(type: CBUUID(string: BLEWire.notice), properties: [.notify], value: nil, permissions: [])
            updates = notice
            let service = CBMutableService(type: CBUUID(string: BLEWire.service), primary: true)
            service.characteristics = [challenge, input, notice]
            peripheral.add(service)
        } else {
            advertiseIfNeeded()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard error == nil, !ended else { return }
        serviceAdded = true
        advertiseIfNeeded()
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        guard !ended, characteristic.uuid == CBUUID(string: BLEWire.notice), subscribers.count < 8 else { return }
        subscribers[central.identifier] = central
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        subscribers.removeValue(forKey: central.identifier)
        readers.removeValue(forKey: central.identifier)
        if approved?.identifier == central.identifier {
            approved = nil
            binding = nil
            transfers.values.forEach { onUnavailable($0.token) }
            transfers.removeAll()
            queue.removeAll()
            onConnectionChanged(false)
            advertiseIfNeeded()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        let id = request.central.identifier
        guard !ended, subscribers[id] != nil,
              request.characteristic.uuid == CBUUID(string: BLEWire.challenge) else {
            peripheral.respond(to: request, withResult: .readNotPermitted)
            return
        }
        if request.offset == 0 {
            if let old = readers[id], old.1 > Date().addingTimeInterval(13) {
                peripheral.respond(to: request, withResult: .unlikelyError)
                return
            }
            readers[id] = (wire.signedChallenge(), Date().addingTimeInterval(15))
        }
        guard let (data, expires) = readers[id], expires > Date(), request.offset < data.count else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = Data(data.dropFirst(request.offset))
        peripheral.respond(to: request, withResult: .success)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard requests.count == 1, let r = requests.first else {
            if let r = requests.first { peripheral.respond(to: r, withResult: .invalidAttributeValueLength) }
            return
        }
        let id = r.central.identifier
        guard !ended, r.offset == 0, r.characteristic.uuid == CBUUID(string: BLEWire.input),
              let data = r.value, subscribers[id] != nil else {
            peripheral.respond(to: r, withResult: .writeNotPermitted)
            return
        }
        // Proof handshake (allows seamless re-authentication if a previous central dropped silently).
        if let (challenge, expires) = readers[id], expires > Date(), wire.acceptsProof(data, challenge: challenge) {
            readers.removeValue(forKey: id)
            let replacing = (approved != nil && approved?.identifier != id)
            if replacing {
                transfers.values.forEach { onUnavailable($0.token) }
                transfers.removeAll()
                queue.removeAll()
            }
            approved = r.central
            binding = challenge
            peripheral.stopAdvertising()
            peripheral.respond(to: r, withResult: .success)
            onConnectionChanged(true)
            return
        }
        guard approved?.identifier == id, let binding else {
            peripheral.respond(to: r, withResult: .writeNotPermitted)
            return
        }
        if data.count == BLEWire.readySize, let state = wire.readyState(data, binding: binding) {
            peripheral.respond(to: r, withResult: .success)
            onReadyState(state)
            return
        }
        if data.count == BLEWire.ackSize {
            let nonce = Data(data.prefix(12))
            if let t = transfers[nonce], t.valid(), t.chunks.isEmpty,
               let st = wire.status(data, nonce: nonce, binding: binding) {
                if [65, 78, 70].contains(st) {
                    transfers.removeValue(forKey: nonce)
                }
                peripheral.respond(to: r, withResult: .success)
                onStatus(t.token, st)
                return
            }
        }
        peripheral.respond(to: r, withResult: .writeNotPermitted)
    }

    func send(raw: Data, token: String, expires: Int) -> Bool {
        prune()
        guard ready, let approved, let binding, updates != nil else { return false }
        guard transfers.count < 16, queue.count < 4 else { return false }
        guard expires > Int(Date().timeIntervalSince1970) else { return false }
        guard let frame = try? wire.seal(raw, binding: binding) else { return false }
        guard let chunks = BLEParts.split(frame, mtu: approved.maximumUpdateValueLength) else { return false }
        let nonce = Data(frame.dropFirst().prefix(12))
        guard transfers[nonce] == nil else { return false }
        transfers[nonce] = Transfer(token: token, nonce: nonce, expires: expires, started: ProcessInfo.processInfo.systemUptime, chunks: chunks)
        queue.append(nonce)
        pump()
        return true
    }

    private func prune() {
        for key in Array(transfers.keys) {
            guard let t = transfers[key], !t.valid() else { continue }
            if !t.chunks.isEmpty { onUnavailable(t.token) }
            transfers.removeValue(forKey: key)
        }
        queue = queue.filter { transfers[$0] != nil }
    }

    private func pump() {
        prune()
        guard ready, let approved, let manager, let updates else { return }
        while let key = queue.first, var t = transfers[key] {
            if t.chunks.isEmpty { queue.removeFirst(); continue }
            guard t.valid() else { prune(); continue }
            guard manager.updateValue(t.chunks[0], for: updates, onSubscribedCentrals: [approved]) else { return }
            t.chunks.removeFirst()
            transfers[key] = t
        }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        pump()
    }
}
