import Foundation
import Network
import SystemConfiguration

enum NetworkAddress {
    static func privateAddress(_ value:String)->Bool {
        guard let ip=IPv4Address(value) else{return false}
        let b=Array(ip.rawValue)
        return b[0]==10 || (b[0]==172 && (16...31).contains(b[1])) || (b[0]==192 && b[1]==168)
    }

    // A single private address on the primary physical interface. Do not fall back
    // to a random tunnel, cellular or loopback address when selection is ambiguous.
    static func choose(interface:String?, addresses:[String])->String? {
        guard let interface, interface.hasPrefix("en"),
              !interface.dropFirst(2).isEmpty, interface.dropFirst(2).allSatisfy({$0 >= "0" && $0 <= "9"}) else{return nil}
        let options=Set(addresses.filter(privateAddress))
        return options.count==1 ? options.first:nil
    }

    static func primary()->String? {
        guard let store=SCDynamicStoreCreate(nil,"R53 Eşle" as CFString,nil,nil),
              let global=SCDynamicStoreCopyValue(store,"State:/Network/Global/IPv4" as CFString) as? [String:Any],
              let service=global["PrimaryService"] as? String,
              let interface=global["PrimaryInterface"] as? String,
              let state=SCDynamicStoreCopyValue(store,("State:/Network/Service/"+service+"/IPv4") as CFString) as? [String:Any],
              let addresses=state["Addresses"] as? [String] else{return nil}
        if let reported=state["InterfaceName"] as? String,reported != interface{return nil}
        return choose(interface:interface,addresses:addresses)
    }
}
