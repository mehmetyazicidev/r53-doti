import Foundation

// Only fixed enumerated details. No arbitrary command, path or output is transported.
// Ticket is a short-lived comparison label, NOT a live approval/RPC identity.
struct Ticket {
    static let commands = ["1":"pwd", "2":"/bin/pwd", "3":"git status --short", "4":"git diff --stat","5":"xcodebuild -version","6":"/usr/bin/true","7":"/usr/bin/uname","8":"/usr/bin/sw_vers","9":"/usr/bin/uname -m","A":"/usr/bin/xcode-select -p"]
    let code:String
    let expires:Int
    let category:String
    let action:String
    let scope:String
    let bytes:Data
    init?(_ raw:Data, now:Int) {
        let chars=Array(raw)
        guard chars.count==25,
            chars.prefix(12).allSatisfy({(48...57).contains($0)||(65...70).contains($0)}),
            chars[12..<22].allSatisfy({(48...57).contains($0)}),
            let end=Int(String(decoding:chars[12..<22],as:UTF8.self)),end>now,end<=now+25 else{return nil}
        let c=String(decoding:[chars[22]],as:UTF8.self)
        let a=String(decoding:[chars[23]],as:UTF8.self)
        let s=String(decoding:[chars[24]],as:UTF8.self)
        guard ["C","P","M","U"].contains(c),["R","S"].contains(s),
            a=="0" || (c=="C" && Self.commands[a] != nil) else{return nil}
        code=String(decoding:chars.prefix(12),as:UTF8.self);expires=end;category=c;action=a;scope=s;bytes=raw
    }
    var categoryLabel:String {
        switch category {
        case "C":return "Kabuk komutu"
        case "P":return "Dosya değişikliği"
        case "M":return "MCP aracı"
        default:return "Diğer izin"
        }
    }
    var scopeLabel:String {scope=="R" ? "R53Watch" : "R53Watch alt klasörü"}
    var actionLabel:String {
        if let cmd=Self.commands[action],category=="C"{return "Tam komut: "+cmd}
        return "Ayrıntıları Mac’te incele"
    }
}
struct Inbox {
    private var seen=[String:Int]()
    mutating func accept(_ bytes:Data,now:Int=Int(Date().timeIntervalSince1970))->Ticket?{
        seen=seen.filter{$0.value>now}
        guard let t=Ticket(bytes,now:now),seen.count<64,seen[t.code]==nil else{return nil}
        seen[t.code]=t.expires
        return t
    }
}

struct ReplyTrial {
    let id = UUID().uuidString.replacingOccurrences(of:"-",with:"")
    let started: Int
    let uptime = ProcessInfo.processInfo.systemUptime
    var expires: Int { started + 60 }
    var packet: [String:Any] { ["v":13,"kind":"trial","id":id,"expires":expires] }
    func valid(_ now:Int) -> Bool {
        now >= started && now < expires && ProcessInfo.processInfo.systemUptime - uptime < 60
    }
    func result(_ p:[String:Any], now:Int) -> String? {
        guard valid(now), p.count == 5, p["v"] as? Int == 13,
              p["kind"] as? String == "trialReply", p["id"] as? String == id,
              p["expires"] as? Int == expires, let choice = p["choice"] as? String,
              choice == "yes" || choice == "no" else { return nil }
        return choice == "yes" ? "Onay" : "Ret"
    }
}

extension ReplyTrial {
    func phase(background:Bool, returned:Bool, active:Bool) -> String {
        guard background else { return "Uygulama arka plana geçmedi." }
        if returned || active { return "Uygulama öne döndükten sonra." }
        return "Uygulama öne dönmeden önce."
    }
}

struct Request {
    let ticket: Ticket
    let token:String
    let started = ProcessInfo.processInfo.systemUptime
    static let empty=String(repeating:"0",count:32)
    var live:Bool { token != Self.empty }
    func valid(_ now:Int=Int(Date().timeIntervalSince1970))->Bool {
        ticket.expires>now && ticket.expires<=now+25 && ProcessInfo.processInfo.systemUptime-started<25
    }
    init?(_ frame:Data,_ inbox:inout Inbox){
        guard frame.count==57,let t=inbox.accept(Data(frame.prefix(25))),
              frame.suffix(32).allSatisfy({(48...57).contains($0)||(65...70).contains($0)}) else{return nil}
        let id=String(decoding:frame.suffix(32),as:UTF8.self)
        guard id==Self.empty || (t.category=="C" && t.scope=="R" && ["2","6","7","8","9","A"].contains(t.action)) else{return nil}
        ticket=t;token=id
    }
    func reply(_ p:[String:Any])->Data? {
        guard live,valid(),p.count==5,p["kind"] as? String=="answer",p["v"] as? Int==14,
            p["id"] as? String==token,p["expires"] as? Int==ticket.expires,
            let choice=p["choice"] as? String,["yes","no"].contains(choice) else{return nil}
        return Data((token+(choice=="yes" ? "Y":"N")).utf8)
    }
    func matches(_ data:Data)->Bool {
        live && valid() && data.count==33 && data.prefix(32)==Data(token.utf8) && [89,78,88].contains(data.last!)
    }
}

struct NoticeText {
    static let size = 321
    let project: String
    let summary: String

    static func compact(_ text: String, bytes: Int, chars: Int) -> String {
        var result = ""
        for c in text {
            if result.utf8.count + c.utf8.count > bytes || result.count == chars { break }
            result.append(c)
        }
        return result
    }

    static func display(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.unicodeScalars.map {
            CharacterSet.alphanumerics.contains($0) || " ·.,?!()-+&’'".unicodeScalars.contains($0) ? String($0) : " "
        }.joined().split(separator:" ").joined(separator:" ")
    }

    // The entire literal command must fit in the notification title.
    static let commands:Set<String>=[
        // Existing core commands
        "/bin/pwd","/bin/ls","/usr/bin/uname -m","/usr/bin/sw_vers",
        // Daily & macOS system (read-only)
        "/bin/ls -la","/usr/bin/whoami","/usr/bin/id","/bin/hostname",
        "/bin/date","/usr/bin/uptime","/bin/df -h",
        // Developer & Git (read-only)
        "/usr/bin/git status","git status","git status --short",
        "git diff --stat","git log -n 5 --oneline","git branch --show-current",
        // Toolchains & runtimes (read-only version/path checks)
        "/usr/bin/xcode-select -p","xcodebuild -version","swift --version",
        "node -v","npm -v","python3 --version","brew --version","flutter --version",
        // Design & display (read-only)
        "system_profiler SPDisplaysDataType"
    ]
    static func single(project:String,input:[String:Any])->NoticeText? {
        guard Set(input.keys).isSubset(of:["command","description"]),
              let command=input["command"] as? String, commands.contains(command),
              !project.isEmpty, project.utf8.count<=64, project.count<=28,
              display(project)==project else{return nil}
        return NoticeText(project:project,summary:command)
    }

    var fields: Data {
        func pad(_ s:String,_ length:Int)->Data {
            let bytes=Data(s.utf8)
            return bytes + Data(repeating:0,count:length-bytes.count)
        }
        return pad(project,64) + pad(summary,200)
    }

    static func decode(_ data:Data)->NoticeText? {
        guard data.count == size, data.dropFirst(22).prefix(3) == Data("P20".utf8) else { return nil }
        func read(_ bytes:Data, _ limit:Int)->String? {
            let body=bytes.prefix(while:{$0 != 0})
            guard bytes.dropFirst(body.count).allSatisfy({$0==0}), let s=String(data:body,encoding:.utf8),
                  !s.isEmpty, s.count<=limit else {return nil}
            return s
        }
        guard let p=read(data.dropFirst(57).prefix(64),28),let s=read(data.suffix(200),100) else {return nil}
        return single(project:p,input:["command":s])
    }
}

// A is a v20 one-shot answer. Never accept v19 continueReview or native Y.
// Separate framing, token and reply alphabet from native approvals.
struct ProjectNotice {
    let text:NoticeText, code:String, token:String, expires:Int
    private let start=ProcessInfo.processInfo.systemUptime
    init?(_ data:Data) {
        guard let t=NoticeText.decode(data) else{return nil}
        let prefix=data.prefix(12), id=data.dropFirst(25).prefix(32)
        guard (prefix+id).allSatisfy({(48...57).contains($0)||(65...70).contains($0)}),
              data.dropFirst(12).prefix(10).allSatisfy({(48...57).contains($0)}),
              let end=Int(String(decoding:data.dropFirst(12).prefix(10),as:UTF8.self)) else{return nil}
        code=String(decoding:prefix,as:UTF8.self);token=String(decoding:id,as:UTF8.self)
        text=t;expires=end
        guard token != Request.empty, valid else{return nil}
    }
    var valid:Bool {
        let now=Int(Date().timeIntervalSince1970)
        return expires>now && expires<=now+25 && ProcessInfo.processInfo.systemUptime-start<25
    }
    func matches(_ data:Data,status:UInt8)->Bool {
        valid && [78,65,80,87,70,83].contains(status) && data==Data(token.utf8)+Data([status])
    }
    var packet:[String:Any]{["v":20,"kind":"project","code":code,"id":token,"expires":expires,"project":text.project,"summary":text.summary]}
    func answer(_ p:[String:Any])->UInt8? {
        guard valid,p.count==6,p["code"] as? String==code,p["v"] as? Int==20,p["id"] as? String==token,
              p["expires"] as? Int==expires,p["kind"] as? String=="projectAnswer" else{return nil}
        switch p["choice"] as? String {case "deny":return 78;case "allowOnce":return 65;case "seen":return 87;default:return nil}
    }
}

// Bridge.route serializes P20 requests on a single authenticated stream.
// A new token supersedes the old one even if Codex closed its pipe early.
struct ProjectInbox {
    private var seen = [String: Int]()
    private(set) var current: ProjectNotice?

    mutating func receive(_ frame: Data) -> ProjectNotice? {
        let now = Int(Date().timeIntervalSince1970)
        seen = seen.filter { $0.value > now }
        guard let notice = ProjectNotice(frame), seen.count < 64,
              seen[notice.token] == nil else { return nil }
        seen[notice.token] = notice.expires
        current = notice
        return notice
    }

    mutating func finish(_ token: String) {
        if current?.token == token { current = nil }
    }
}

// This handshake has no decision or command. A v14-only installation stays
// available for native R53Watch cards, never for a one-shot decision.
struct OnceProbe {
    let id=UUID().uuidString.replacingOccurrences(of:"-",with:"")
    let lifetime:Int
    let expires:Int
    init(retry:Bool=false) {
        // Leave room inside the watch's 12 s maximum for a lagging watch clock.
        lifetime=retry ? 8 : 12
        expires=Int(Date().timeIntervalSince1970)+lifetime
    }
    let started=ProcessInfo.processInfo.systemUptime
    var packet:[String:Any] {["v":20,"kind":"onceProbe","id":id,"expires":expires]}
    func matches(_ data:[String:Any])->Bool {
        data.count==4 && data["v"] as? Int==20 && data["kind"] as? String=="onceReady"
        && data["id"] as? String==id && data["expires"] as? Int==expires
        && Int(Date().timeIntervalSince1970)<expires && ProcessInfo.processInfo.systemUptime-started<Double(lifetime)
    }
}
