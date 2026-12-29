import Foundation
import Network
import Security

struct LocalLink {
    let ip: IPv4Address
    let port: NWEndpoint.Port
    let secret: Data
    // Application-layer incompatibility marker; persistent pairing uses v10.
    static let hello: UInt8 = 14
    static func acceptsHello(_ data: Data) -> Bool { data == Data([hello]) }

    init?(_ code: String, loopback: Bool = false) {
        let parts = code.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "R53v10", let ip = IPv4Address(String(parts[1])),
              let raw = UInt16(parts[2]), raw >= 1024, let port = NWEndpoint.Port(rawValue: raw),
              let secret = Data(base64Encoded: String(parts[3])), secret.count == 32 else { return nil }
        let b = Array(ip.rawValue)
        guard loopback ? b == [127,0,0,1] :
            (b[0] == 10 || (b[0] == 172 && (16...31).contains(b[1])) || (b[0] == 192 && b[1] == 168)) else { return nil }
        self.ip = ip; self.port = port; self.secret = secret
    }

    // Restrict the pairing channel to TLS_PSK_WITH_AES_128_GCM_SHA256.
    static func paired(_ connection: NWConnection) -> Bool {
        guard let meta = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata else { return false }
        return sec_protocol_metadata_get_negotiated_tls_ciphersuite(meta.securityProtocolMetadata).rawValue == 0x00A8
    }

    func parameters() -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        let psk = secret.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("r53-v10".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, psk as __DispatchData, identity as __DispatchData)
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: 0x00A8)!)
        let tcp=NWProtocolTCP.Options()
        tcp.enableKeepalive=true
        tcp.keepaliveIdle=20
        tcp.keepaliveInterval=5
        tcp.keepaliveCount=3
        let params = NWParameters(tls: tls, tcp: tcp)
        params.includePeerToPeer = false
        params.prohibitedInterfaceTypes = [.cellular]
        params.acceptLocalOnly = true
        return params
    }

    func connect() -> NWConnection {
        NWConnection(host: .ipv4(ip), port: port, using: parameters())
    }
}

import CryptoKit

extension LocalLink {
    static let serviceType = "_r53codex._tcp"
    var serviceName:String {
        "R53-" + SHA256.hash(data:secret).prefix(10).map{String(format:"%02x",$0)}.joined()
    }
    var address:String {ip.rawValue.map{String($0)}.joined(separator:".")}
    var encoded:String {"R53v10|\(address)|\(port.rawValue)|\(secret.base64EncodedString())"}
    private static var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"com.r53ajans.r53watch.live.v10",
         kSecAttrAccount as String:"paired-device",
         kSecAttrSynchronizable as String:false]
    }
    static func load() throws -> LocalLink? {
        var q=query
        q[kSecReturnData as String]=true
        var item:CFTypeRef?
        let result=SecItemCopyMatching(q as CFDictionary,&item)
        if result==errSecItemNotFound{return nil}
        guard result==errSecSuccess,let data=item as? Data,
              let raw=String(data:data,encoding:.utf8),let link=LocalLink(raw) else{throw CocoaError(.fileReadNoPermission)}
        return link
    }
    func remember()->Bool {
        var q=Self.query
        q[kSecValueData as String]=Data(encoded.utf8)
        #if os(iOS)
        q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        let result=SecItemAdd(q as CFDictionary,nil)
        return result==errSecSuccess || (result==errSecDuplicateItem && (try? Self.load())?.secret==secret)
    }
    static func forget()->Bool {
        let result=SecItemDelete(query as CFDictionary)
        return result==errSecSuccess || result==errSecItemNotFound
    }
}
