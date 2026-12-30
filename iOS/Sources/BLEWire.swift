import Foundation
import CryptoKit

// Distinct BLE service for Live P20 (allowOnce / deny + Garmin readiness).
// Reuses the paired 32-byte Keychain secret with HKDF-SHA256 domain separation.
// Zero plaintext in advertising or GATT payloads.
struct BLEWire {
    static let service = "5A53D401-463A-4B19-A02C-0D724C8B3180"
    static let challenge = "5A53D402-463A-4B19-A02C-0D724C8B3180"
    static let input = "5A53D403-463A-4B19-A02C-0D724C8B3180"
    static let notice = "5A53D404-463A-4B19-A02C-0D724C8B3180"
    static let plainSize = 321
    static let frameSize = 350 // 1 version + 12 nonce + 321 plaintext + 16 tag
    static let ackSize = 45    // 12 nonce + 1 status + 32 HMAC
    static let readySize = 34  // 1 'R' + 1 state('L'/'G'/'T') + 32 HMAC
    static let validStatuses: Set<UInt8> = [80, 83, 87, 65, 78, 70]
    static let validReadyStates: Set<UInt8> = [76, 71, 84]

    let macKey: SymmetricKey
    let phoneKey: SymmetricKey
    let noticeKey: SymmetricKey
    let replyKey: SymmetricKey

    init?(secret: Data) {
        guard secret.count == 32 else { return nil }
        let k = SymmetricKey(data: secret)
        func derive(_ label: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(
                inputKeyMaterial: k,
                salt: Data("R53DotiBLE-P20-v1".utf8),
                info: Data(label.utf8),
                outputByteCount: 32
            )
        }
        macKey = derive("mac-challenge")
        phoneKey = derive("phone-proof")
        noticeKey = derive("mac-notice")
        replyKey = derive("phone-reply")
    }

    func signedChallenge() -> Data {
        var rng = SystemRandomNumberGenerator()
        let nonce = Data((0..<16).map { _ in UInt8.random(in: 0...255, using: &rng) })
        return nonce + Data(HMAC<SHA256>.authenticationCode(for: nonce, using: macKey))
    }

    func phoneProof(_ c: Data) -> Data? {
        guard c.count == 48,
              HMAC<SHA256>.isValidAuthenticationCode(c.suffix(32), authenticating: c.prefix(16), using: macKey) else {
            return nil
        }
        return Data(HMAC<SHA256>.authenticationCode(for: c, using: phoneKey))
    }

    func acceptsProof(_ p: Data, challenge: Data) -> Bool {
        p.count == 32 &&
        challenge.count == 48 &&
        HMAC<SHA256>.isValidAuthenticationCode(p, authenticating: challenge, using: phoneKey)
    }

    func seal(_ raw: Data, binding: Data) throws -> Data {
        guard binding.count == 48, raw.count == Self.plainSize else { throw Invalid.frame }
        let box = try AES.GCM.seal(raw, using: noticeKey, authenticating: Data([2]) + binding)
        guard let combined = box.combined, combined.count + 1 == Self.frameSize else { throw Invalid.frame }
        return Data([2]) + combined
    }

    struct Opened {
        let nonce: Data
        let payload: Data
    }

    func open(_ f: Data, binding: Data) -> Opened? {
        guard binding.count == 48, f.count == Self.frameSize, f.first == 2,
              let b = try? AES.GCM.SealedBox(combined: f.dropFirst()),
              let bytes = try? AES.GCM.open(b, using: noticeKey, authenticating: Data([2]) + binding),
              bytes.count == Self.plainSize else {
            return nil
        }
        return Opened(nonce: Data(f.dropFirst().prefix(12)), payload: bytes)
    }

    func ack(nonce: Data, status: UInt8, binding: Data) -> Data? {
        guard nonce.count == 12, binding.count == 48, Self.validStatuses.contains(status) else { return nil }
        let m = nonce + Data([status])
        return m + Data(HMAC<SHA256>.authenticationCode(for: binding + m, using: replyKey))
    }

    func status(_ frame: Data, nonce: Data, binding: Data) -> UInt8? {
        guard binding.count == 48, nonce.count == 12, frame.count == Self.ackSize,
              frame.prefix(12) == nonce,
              Self.validStatuses.contains(frame[12]),
              HMAC<SHA256>.isValidAuthenticationCode(frame.suffix(32), authenticating: binding + frame.prefix(13), using: replyKey) else {
            return nil
        }
        return frame[12]
    }

    func readyFrame(state: UInt8, binding: Data) -> Data? {
        guard binding.count == 48, Self.validReadyStates.contains(state) else { return nil }
        let m = Data([0x52, state])
        return m + Data(HMAC<SHA256>.authenticationCode(for: binding + m, using: replyKey))
    }

    func readyState(_ frame: Data, binding: Data) -> UInt8? {
        guard binding.count == 48, frame.count == Self.readySize,
              frame[0] == 0x52, Self.validReadyStates.contains(frame[1]),
              HMAC<SHA256>.isValidAuthenticationCode(frame.suffix(32), authenticating: binding + frame.prefix(2), using: replyKey) else {
            return nil
        }
        return frame[1]
    }

    enum Invalid: Error { case frame }
}

// Chunks a 350-byte sealed frame into ATT-safe fragments with 14-byte header:
// nonce(12) + index(1) + total(1). AEAD on the reassembled frame verifies all bytes.
struct BLEParts {
    static func split(_ frame: Data, mtu: Int) -> [Data]? {
        guard frame.count == BLEWire.frameSize, frame.first == 2, mtu >= 37 else { return nil }
        let width = min(128, mtu - 14)
        let total = (frame.count + width - 1) / width
        guard total <= 16 else { return nil }
        let id = Data(frame.dropFirst().prefix(12))
        return (0..<total).map { i in
            id + Data([UInt8(i), UInt8(total)]) + frame.subdata(in: i * width..<min(frame.count, (i + 1) * width))
        }
    }

    private struct Pending {
        let start: TimeInterval
        let total: Int
        var parts: [Int: Data]
    }

    private var pending = [Data: Pending]()
    private var completed = Set<Data>()
    private var lastTime: TimeInterval = 0

    mutating func add(_ fragment: Data, uptime: TimeInterval) -> Data? {
        guard uptime >= lastTime, fragment.count >= 15, fragment.count <= 142 else { return nil }
        lastTime = uptime
        pending = pending.filter { uptime >= $0.value.start && uptime - $0.value.start < 5 }
        let id = Data(fragment.prefix(12))
        let index = Int(fragment[12])
        let total = Int(fragment[13])
        guard (1...16).contains(total), index < total, !completed.contains(id) else { return nil }
        if completed.count >= 512 { completed.removeAll(keepingCapacity: true) }
        let chunk = Data(fragment.dropFirst(14))
        var p = pending[id] ?? Pending(start: uptime, total: total, parts: [:])
        guard p.total == total, pending[id] != nil || pending.count < 4 else { return nil }
        if let existing = p.parts[index] {
            if existing != chunk { pending.removeValue(forKey: id); completed.insert(id) }
            return nil
        }
        p.parts[index] = chunk
        guard p.parts.values.reduce(0, { $0 + $1.count }) <= BLEWire.frameSize else {
            pending.removeValue(forKey: id); completed.insert(id); return nil
        }
        if p.parts.count < total { pending[id] = p; return nil }
        pending.removeValue(forKey: id); completed.insert(id)
        let data = (0..<total).reduce(into: Data()) { r, i in if let part = p.parts[i] { r.append(part) } }
        guard data.count == BLEWire.frameSize, data.first == 2, Data(data.dropFirst().prefix(12)) == id else { return nil }
        return data
    }
}
