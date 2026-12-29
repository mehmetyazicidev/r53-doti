import Foundation
import CryptoKit
import CoreFoundation

typealias JSONObject = [String:Any]
enum RPCID:Hashable {
    case int(Int64), text(String)
    init?(_ raw:Any?) {
        if let s=raw as? String,!s.isEmpty,s.utf8.count<=256 {self = .text(s);return}
        guard let n=raw as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(),
              !["d","f"].contains(String(cString:n.objCType)),let x=Int64(n.stringValue) else{return nil}
        self = .int(x)
    }
    var json:Any {switch self{case .int(let n):return n;case .text(let s):return s}}
    var label:String {switch self{case .int(let n):return "#\(n)";case .text(let s):return "text:\(s)"}}
}
// Fixed fabricated values. Separate from selected user project/task and live runs.
enum WatchFixtureScope {
    static let root="/fixture/r53-doti"
    static let project="Doti Test"
    static let task="Two synthetic read-only permission examples. No command execution."
}
struct Pending:Identifiable {
    let id:Data, binding:Data, rpc:RPCID, thread:String, turn:String, item:String
    let project:String, root:String, command:String, reason:String, decisions:Set<String>
    let context:String, remoteDeadline:Double, localDeadline:Double
    let remoteEligible:Bool
    let native:Bool
    // Keep the raw command for lifecycle checks and the full context binding.
    var watchCommand:String? { DotiProtocol.knownCommand(command) }
    var negativeChoice:OwnerDecision { decisions.contains("decline") ? .decline : .cancel }
    func resultLabel(_ outcome:String)->String {
        let source = sent == nil ? "" : (sentViaWatch ? "Saat · " : "Mac · ")
        switch outcome {
        case "completed":return source+"Tek seferlik onay · Komut tamamlandı"
        case "declined":return source+"Reddedildi"
        case "canceled":return source+"Görev iptal edildi"
        case "failed":return source+"Komut başarısız"
        default:return source+"İstek kapandı · Sonuç doğrulanamadı"
        }
    }
    var watchDecisionMask:UInt8 {
        guard decisions.contains("accept") else{return 0}
        return 1 | (decisions.contains("decline") ? 2:0) | (decisions.contains("cancel") ? 4:0)
    }
    var watchAnswered=false, sent:String?, sentViaWatch=false, resolved=false, outcome:String?
}
enum CorePhase:String {case idle,initializing,startingThread,startingTurn,running,finished,failed}
enum OwnerDecision:String {case acceptOnce="accept",decline="decline",cancel="cancel"}
enum GuardError:Error {case invalid}
struct DotiProtocol {
    static let exact:Set<String>=["/bin/pwd","/usr/bin/true","/usr/bin/uname","/usr/bin/sw_vers","/usr/bin/uname -m","/usr/bin/xcode-select -p"]
    static let maxFrame=1024*1024
    let root:String, project:String, task:String
    // Real product must confirm effective manual reviewer from official runtime,
    // not permissionMode or a boolean from the server request. Fixture only.
    let verifiedManualReviewer:Bool
    let liveSession:Bool
    var effectiveReviewer:String?
    private(set) var liveWatchAuthorized:Bool
    private var effectiveContext:JSONObject=[:]
    let transportNonce:Data
    var phase:CorePhase = .idle
    var thread:String?,session:String?,turn:String?,provisionalThread:String?,provisionalTurn:String?
    var records:[Pending]=[], notices:[String]=[], output="", startedItems:[String:JSONObject]=[:]
    var usedRPC=Set<RPCID>(), retiredItems=Set<String>(), lastTime:Double=0
    var blockReason:String?
    init(root:String,project:String,task:String,verifiedManualReviewer:Bool=false,liveSession:Bool=false,liveWatchAuthorized:Bool=false) {
        self.root=root;self.project=project;self.task=task;self.verifiedManualReviewer=verifiedManualReviewer;self.liveSession=liveSession
        #if DOTI_LIVE_WATCH_REVIEWED || DOTI_NATIVE_ROUTE_TEST
        self.liveWatchAuthorized=liveSession && liveWatchAuthorized
        #else
        self.liveWatchAuthorized=false
        #endif
        transportNonce=Data((0..<16).map{_ in UInt8.random(in:0...255)})
    }
    mutating func begin()->JSONObject? {
        guard phase == .idle,!task.isEmpty,task.utf8.count<=32768 else{return nil}
        phase = .initializing
        var p:JSONObject=["clientInfo":["name":"r53_doti","title":"R53 Doti","version":"0.1.0"]]
        // 0.180 experimental response exposes permission profile provenance.
        // Observe only; no permission or reviewer override/capability requested.
        if liveSession {p["capabilities"]=["experimentalApi":true,"requestAttestation":false]}
        return ["id":0,"method":"initialize","params":p]
    }
    mutating func fail(_ text:String) {phase = .failed;blockReason=text; notices.append(text);for i in records.indices where records[i].outcome==nil {records[i].resolved=true}}
    mutating func observe(_ t:Double)->Bool {
        guard t.isFinite,t>=lastTime else{fail("Saat / bağlantı değişti; karar kapatıldı.");return false};lastTime=t
        return phase != .failed && phase != .finished
    }
    func field(_ x:JSONObject,_ k:String,max:Int=4096)->String? {
        guard let s=x[k] as? String,!s.isEmpty,s.utf8.count<=max,!s.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else{return nil};return s
    }
    func match(_ p:JSONObject)->Bool {
        p["threadId"] as? String==thread && p["turnId"] as? String==turn && thread != nil && turn != nil
    }
    func concise(_ t:String,_ cap:Int)->Bool {!t.isEmpty && t.utf8.count<=cap && t.utf8.allSatisfy{(32...126).contains($0)}}
    func canon(_ x:JSONObject)->Data? {try? JSONSerialization.data(withJSONObject:x,options:[.sortedKeys,.withoutEscapingSlashes])}
    // Tagged rust-v0.180.0 ThreadStartResponse, ActivePermissionProfile,
    // SandboxPolicy, ApprovalsReviewer, AskForApproval. Never infer effective
    // context from absence or select a profile on the user's behalf.
    private func exactBool(_ raw:Any?,_ expected:Bool)->Bool {
        guard let n=raw as? NSNumber,CFGetTypeID(n)==CFBooleanGetTypeID() else{return false}
        return n.boolValue==expected
    }
    private mutating func verifyLiveThread(_ result:JSONObject,_ t:JSONObject)->Bool {
        guard t["cwd"] as? String==root,result["cwd"] as? String==root,
              t["cliVersion"] as? String=="0.180.0",t["forkedFromId"] is NSNull,t["parentThreadId"] is NSNull,
              (t["turns"] as? [Any])?.isEmpty==true,
              (t["status"] as? JSONObject)?["type"] as? String=="idle",
              let policy=result["approvalPolicy"] as? String,["on-request","untrusted"].contains(policy),
              let reviewer=result["approvalsReviewer"] as? String,["user","auto_review","guardian_subagent"].contains(reviewer),
              let profile=result["activePermissionProfile"] as? JSONObject,
              Set(profile.keys).isSubset(of:["id","extends"]),profile["extends"]==nil || profile["extends"] is NSNull,
              let profileID=profile["id"] as? String,
              let sandbox=result["sandbox"] as? JSONObject,exactBool(sandbox["networkAccess"],false),
              let sandboxType=sandbox["type"] as? String else{return false}
        if sandboxType=="readOnly" {
            guard profileID==":read-only",Set(sandbox.keys)==["type","networkAccess"] else{return false}
        }else if sandboxType=="workspaceWrite" {
            guard profileID==":workspace",Set(sandbox.keys)==["type","writableRoots","networkAccess","excludeTmpdirEnvVar","excludeSlashTmp"],
                  let roots=sandbox["writableRoots"] as? [String],roots.count<=1,roots.allSatisfy({$0==root}),
                  (exactBool(sandbox["excludeTmpdirEnvVar"],true) || exactBool(sandbox["excludeTmpdirEnvVar"],false)),
                  (exactBool(sandbox["excludeSlashTmp"],true) || exactBool(sandbox["excludeSlashTmp"],false)) else{return false}
        }else{return false}
        // If experimental roots are separately supplied, require no extra root.
        if let raw=result["runtimeWorkspaceRoots"] {
            guard let roots=raw as? [String],roots.count<=1,roots.allSatisfy({$0==root}) else{return false}
        }
        effectiveReviewer=reviewer
        effectiveContext=["approvalPolicy":policy,"approvalsReviewer":reviewer,"profile":profile,"sandbox":sandbox,"cwd":root]
        guard reviewer=="user",root==Live.root.path else{return false}
        return true
    }
    private func limitNotice(_ value:Any?) -> String? {
        guard let error=value as? JSONObject else{return nil}
        let message=error["message"] as? String ?? ""
        guard error["codexErrorInfo"] as? String=="usageLimitExceeded" || message.lowercased().contains("usage limit") else{return nil}
        var notice="Codex kullanım limiti doldu. Görev durdu."
        if let r=message.range(of:#"(?i)try again at (?:1[0-2]|0?[1-9]):[0-5][0-9] [AP]M\b"#,options:.regularExpression) {
            let parts=message[r].split(separator:" ")
            let time=parts[3].split(separator:":")
            if let h=Int(time[0]) {
                let hour=h%12+(parts[4].uppercased()=="PM" ? 12:0)
                notice += " Codex’in önerdiği saat "+String(format:"%02d",hour)+"."+time[1]+"."
            }
        }
        return notice
    }
    mutating func receive(_ data:Data,now:Double)->[JSONObject] {
        guard observe(now) else{return []}
        guard !data.isEmpty,data.count<=Self.maxFrame,let d=(try? JSONSerialization.jsonObject(with:data)) as? JSONObject else {fail("Geçersiz JSONL çerçevesi");return []}
        if let m=d["method"] as? String {
            let p=d["params"] as? JSONObject ?? [:]
            if d.keys.contains("id") {
                guard let id=RPCID(d["id"]) else{fail("Geçersiz server request ID");return []}
                request(m,p,id,now:now)
            }else{notify(m,p)}
            return []
        }
        guard let id=RPCID(d["id"]),d["error"]==nil,let result=d["result"] as? JSONObject else {fail(limitNotice(d["error"]) ?? "Codex beklenmeyen yanıt verdi.");return []}
        switch (phase,id) {
        case (.initializing,.int(0)):
            phase = .startingThread
            // The owner requested human review for this project only.
            return [["method":"initialized","params":[:]],["id":1,"method":"thread/start","params":["cwd":root,"approvalsReviewer":"user"]]]
        case (.startingThread,.int(1)):
            guard let t=result["thread"] as? JSONObject,let v=field(t,"id",max:256),let s=field(t,"sessionId",max:256),v==s,
                  provisionalThread==nil || provisionalThread==v else{fail("Yeni oturum kimliği doğrulanamadı");return []}
            if liveSession && !verifyLiveThread(result,t) {fail("Etkin proje veya izin profili doğrulanamadı; görev gönderilmedi.");return []}
            thread=v;session=s;phase = .startingTurn
            return [["id":2,"method":"turn/start","params":["threadId":v,"input":[["type":"text","text":task]]]]]
        case (.startingTurn,.int(2)):
            guard let t=result["turn"] as? JSONObject,let v=field(t,"id",max:256),
                  provisionalTurn==nil || provisionalTurn==v else{fail("Turn kimliği doğrulanamadı");return []}
            turn=v;phase = .running;return []
        default: fail("Eşleşmeyen RPC yanıtı");return []
        }
    }
    mutating func notify(_ m:String,_ p:JSONObject) {
        switch m {
        case "thread/started":
            guard let t=p["thread"] as? JSONObject,let id=field(t,"id",max:256) else{fail("thread/start bildirimi eksik");return}
            if phase == .startingThread {if provisionalThread != nil && provisionalThread != id {fail("Thread uyuşmazlığı")} else {provisionalThread=id}}
            else if let thread,thread != id {fail("Başka thread bildirimi")}
        case "turn/started":
            guard p["threadId"] as? String==thread,let t=p["turn"] as? JSONObject,let id=field(t,"id",max:256) else{fail("Turn scope uyuşmazlığı");return}
            if phase == .startingTurn {if provisionalTurn != nil && provisionalTurn != id {fail("Turn uyuşmazlığı")} else {provisionalTurn=id;turn=id}}
            else if turn != id {fail("Başka turn bildirimi")}
        case "thread/settings/updated":
            // A settings change after the verified startup invalidates the entire
            // native decision context, rather than assuming inherited reviewer stays.
            if liveSession,thread != nil,p["threadId"] as? String==thread {
                guard let settings=p["threadSettings"] as? JSONObject,
                      let policy=settings["approvalPolicy"],let reviewer=settings["approvalsReviewer"],let profile=settings["activePermissionProfile"],let sandbox=settings["sandboxPolicy"],let cwd=settings["cwd"],
                      let current=canon(["approvalPolicy":policy,"approvalsReviewer":reviewer,"profile":profile,"sandbox":sandbox,"cwd":cwd]),current==canon(effectiveContext),
                      settings["environments"]==nil || settings["environments"] is NSNull || (settings["environments"] as? [Any])?.isEmpty==true else {disconnectWatch();fail("Etkin oturum ayarları değişti; karar kapatıldı.");return}
            }
        case "item/started":
            guard match(p),let item=p["item"] as? JSONObject,let itemID=field(item,"id",max:256) else {return}
            if item["type"] as? String=="commandExecution" {
                guard startedItems[itemID]==nil,!retiredItems.contains(itemID),startedItems.count+retiredItems.count<64 else{fail("Tekrarlı veya çok fazla item");return}
                startedItems[itemID]=item
            }
        case "item/agentMessage/delta":
            guard match(p),let s=p["delta"] as? String else{return}
            if output.utf8.count+s.utf8.count<=200000 {output+=s}
            else {fail("Çıktı boyutu sınırı")}
        case "serverRequest/resolved":
            guard p["threadId"] as? String==thread,let id=RPCID(p["requestId"]) else{return}
            if let i=records.firstIndex(where:{$0.rpc==id}) {records[i].resolved=true}
        case "item/completed":
            guard match(p),let item=p["item"] as? JSONObject,let itemID=field(item,"id",max:256) else{return}
            // Terminal lifecycle revokes pending authority even for unknown status.
            if item["type"] as? String=="commandExecution" || startedItems[itemID] != nil {
                startedItems.removeValue(forKey:itemID);retiredItems.insert(itemID)
                if retiredItems.count>64 {fail("Çok fazla kapanmış item");return}
                if let i=records.firstIndex(where:{$0.item==itemID}) {
                    records[i].resolved=true
                    if item["type"] as? String=="commandExecution",let status=field(item,"status",max:64) {
                        if liveSession {
                            let r=records[i]
                            guard item["command"] as? String==r.command,item["cwd"] as? String==r.root else{records[i].outcome="cleared";return}
                            // Cancel aborts the turn, unlike decline. Wait for the
                            // authoritative turn terminal status before labeling it.
                            if r.sent=="cancel" {return}
                            if status=="completed",r.sent=="accept",exactInteger(item["exitCode"])==0 {records[i].outcome="completed"}
                            else if status=="declined",r.sent=="decline" {records[i].outcome="declined"}
                            else if status=="failed" || (status=="completed" && (exactInteger(item["exitCode"]) ?? 0) != 0) {records[i].outcome="failed"}
                            else {records[i].outcome="cleared"}
                        }else if ["completed","failed","declined"].contains(status){records[i].outcome=status}
                    }
                }
            }
        case "item/canceled","item/cancelled":
            guard match(p),let itemID=field(p,"itemId",max:256) ?? (p["item"] as? JSONObject).flatMap({field($0,"id",max:256)}) else{return}
            startedItems.removeValue(forKey:itemID);retiredItems.insert(itemID)
            if retiredItems.count>64 {fail("Çok fazla kapanmış item");return}
            if let i=records.firstIndex(where:{$0.item==itemID}) {records[i].resolved=true}
        case "turn/completed":
            guard p["threadId"] as? String==thread,let t=p["turn"] as? JSONObject,t["id"] as? String==turn,
                  let status=field(t,"status",max:64) else{return}
            notices.append("Turn: "+status)
            if status=="failed",let notice=limitNotice(t["error"]) {blockReason=notice}
            phase = status=="completed" ? .finished:.failed
            for i in records.indices {
                records[i].resolved=true
                if liveSession && records[i].outcome==nil && records[i].sent != nil {
                    records[i].outcome=(records[i].sent=="cancel" && status=="interrupted") ? "canceled":"cleared"
                }
            }
        case "error": fail(limitNotice(p["error"]) ?? "Codex hata bildirdi. Ayrıntılar görev sohbetinde.")
        default: break  // unrelated informational event does not create authority
        }
    }
    private func exactInteger(_ raw:Any?)->Int64? {
        guard let n=raw as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(),!["d","f"].contains(String(cString:n.objCType)) else{return nil}
        return Int64(n.stringValue)
    }
    private func sameSimpleAction(_ raw:Any?,command:String)->Bool {
        if raw==nil || raw is NSNull{return true}
        guard let a=raw as? [JSONObject] else{return false}
        if a.isEmpty{return true}
        // Tagged CommandAction's unknown form carries only the very command
        // already rendered in full. No hidden path, args, query or action.
        return a.count==1 && Set(a[0].keys)==["type","command"] && a[0]["type"] as? String=="unknown" && a[0]["command"] as? String==command
    }
    // Never tokenize shell input. Only the literal rendering of a known command is valid.
    static func knownCommand(_ raw:String)->String? {
        exact.first { raw.utf8.elementsEqual($0.utf8) || raw.utf8.elementsEqual("/bin/zsh -lc '\($0)'".utf8) }
    }

    // CLI 0.180 may offer an optional persistent rule alongside a single execution.
    // Verify its exact shape and argv, then discard the option. Never send a rule.
    private func choices(_ p:JSONObject, _ raw:String)->[String]? {
        if let list=p["availableDecisions"] as? [String],
           p["proposedExecpolicyAmendment"] == nil || p["proposedExecpolicyAmendment"] is NSNull {return list}
        guard liveSession, p["environmentId"] as? String=="local",
              let cmd=Self.knownCommand(raw),
              let argv=p["proposedExecpolicyAmendment"] as? [String],
              argv==cmd.components(separatedBy:" "),
              let list=p["availableDecisions"] as? [Any],list.count<=8 else{return nil}
        var result=[String](), seen=false
        for option in list {
            if let choice=option as? String {result.append(choice);continue}
            guard !seen,let entry=option as? JSONObject,entry.count==1,
                  let rule=entry["acceptWithExecpolicyAmendment"] as? JSONObject,rule.count==1,
                  rule["execpolicy_amendment"] as? [String]==argv else{return nil}
            seen=true
        }
        return seen ? result : nil
    }
    private func liveNativeShape(_ p:JSONObject,_ prior:JSONObject)->Bool {
        guard p["kind"] as? String=="command",(p["environmentId"] is NSNull || p["environmentId"] as? String=="local"),
              p["approvalId"]==nil || p["approvalId"] is NSNull,
              let t=exactInteger(p["startedAtMs"]),t>=0 else{return false}
        let now=Date().timeIntervalSince1970*1000
        return Double(t)<=now+5000 && Double(t)>=now-60000
    }
    private var watchAuthority:Bool {liveSession ? liveWatchAuthorized && effectiveReviewer=="user" : verifiedManualReviewer}
    mutating func request(_ m:String,_ p:JSONObject,_ rpc:RPCID,now:Double) {
        guard phase == .running || (phase == .startingTurn && turn != nil),!usedRPC.contains(rpc),records.count<32 else {fail("Beklenmeyen veya tekrarlı server request");return}
        usedRPC.insert(rpc)
        guard (!liveSession || effectiveReviewer=="user"),m=="item/commandExecution/requestApproval",match(p),let item=field(p,"itemId",max:256),!retiredItems.contains(item),
              let prior=startedItems[item],prior["type"] as? String=="commandExecution",
              prior["status"] as? String=="inProgress",
              let cmd=field(p,"command"),let cwd=field(p,"cwd"),cwd==root,
              prior["command"] as? String==cmd,prior["cwd"] as? String==root,
              let list=choices(p,cmd),
              list.count<=8,Set(list).count==list.count,Set(list).contains("accept"),(Set(list).contains("decline") || (liveSession && Set(list).contains("cancel"))),
              !records.contains(where:{$0.item==item}) else {
            blockReason="İstek tam doğrulanamadı veya desteklenmiyor. Karar gönderilmedi; bu özel işi durdurabilirsin."
            notices.append(blockReason!);return
        }
        guard p["reason"]==nil || p["reason"] is NSNull || field(p,"reason",max:4096) != nil else{blockReason="İzin gerekçesi geçersiz";return}
        let reason=field(p,"reason",max:4096) ?? "Codex gerekçe belirtmedi"
        let allowedFields:Set<String>=["kind","startedAtMs","environmentId","threadId","turnId","itemId","reason","command","cwd","commandActions","availableDecisions","networkApprovalContext","proposedExecpolicyAmendment","additionalPermissions","approvalId","proposedNetworkPolicyAmendments"]
        // Any unknown/non-null permission context prevents all candidate decisions.
        let forbidden=["networkApprovalContext","additionalPermissions","proposedNetworkPolicyAmendments"]
        guard (!liveSession || liveNativeShape(p,prior)),Set(p.keys).isSubset(of:allowedFields),forbidden.allSatisfy({p[$0]==nil || p[$0] is NSNull}),
              list.allSatisfy({["accept","decline","cancel","acceptForSession"].contains($0)}),
              let t=thread,let tr=turn,let s=session,
              let immutable=canon(["rpc":rpc.json,"thread":t,"session":s,"turn":tr,"item":item,"root":root,"command":cmd,"reason":reason,"project":project,"params":p,"policy":effectiveContext,"native":liveSession,"deadline":now+25]) else {
            blockReason="Yönetilen ağ / ek yetki / bilinmeyen politika isteği: bu istemci karar vermez.";notices.append(blockReason!);return
        }
        let rid=Data((0..<16).map{_ in UInt8.random(in:0...255)})
        let binding=Data(SHA256.hash(data:immutable+rid+transportNonce))
        let detail=String(data:immutable,encoding:.utf8) ?? ""
        // Max cap + complete context. Manual reviewer proven only in deterministic fixture.
        let _=p["commandActions"]==nil || p["commandActions"] is NSNull || ((p["commandActions"] as? [Any])?.isEmpty==true)
        let action=Self.knownCommand(cmd)
        let wrapped=action != cmd
        let exactActions = !wrapped || ((p["commandActions"] as? [JSONObject])?.count==1 && (prior["commandActions"] as? [JSONObject])?.count==1)
        let nativePreview=exactActions && liveNativeShape(p,prior) && prior["source"] as? String=="agent" && (prior["pluginId"]==nil || prior["pluginId"] is NSNull) && (prior["scriptPath"]==nil || prior["scriptPath"] is NSNull) && (prior["processId"]==nil || prior["processId"] is NSNull) && (prior["executorEnvironmentId"]==nil || prior["executorEnvironmentId"] is NSNull) && (prior["sandboxType"]==nil || prior["sandboxType"] is NSNull) && sameSimpleAction(p["commandActions"],command:action ?? cmd) && sameSimpleAction(prior["commandActions"],command:action ?? cmd)
        let negBits:UInt8=(list.contains("decline") ? 2:0) | (list.contains("cancel") ? 4:0)
        // A negative watch answer stops this turn if no native decline is offered.
        let remote = watchAuthority && liveSession && nativePreview && negBits != 0 && action != nil && root==Live.root.path && project=="R53Watch"
        records.append(Pending(id:rid,binding:binding,rpc:rpc,thread:t,turn:tr,item:item,project:project,root:root,command:cmd,reason:reason,decisions:Set(list),context:detail,remoteDeadline:now+25,localDeadline:now+120,remoteEligible:remote,native:liveSession))
    }
    mutating func watchAnswered(_ id:Data,_ binding:Data,now:Double)->Bool {
        guard observe(now),let i=records.firstIndex(where:{$0.id==id && $0.binding==binding}),
              watchAuthority,records[i].remoteEligible,now<records[i].remoteDeadline,!records[i].resolved,!records[i].watchAnswered,records[i].sent==nil else{return false}
        records[i].watchAnswered=true;return true
    }
    mutating func disconnectWatch(){liveWatchAuthorized=false;for i in records.indices {records[i].watchAnswered=false}}
    mutating func ownerChoice(_ id:Data,_ binding:Data,_ decision:OwnerDecision,remote:Bool,now:Double)->JSONObject? {
        guard observe(now),let i=records.firstIndex(where:{$0.id==id && $0.binding==binding}),
              !records[i].resolved,records[i].sent==nil,!retiredItems.contains(records[i].item),startedItems[records[i].item] != nil,records[i].thread==thread,records[i].turn==turn,
              records[i].decisions.contains(decision.rawValue),now<records[i].localDeadline,
              !remote || (watchAuthority && records[i].remoteEligible && records[i].watchAnswered && now<records[i].remoteDeadline) else {return nil}
        records[i].sent=decision.rawValue;records[i].sentViaWatch=remote
        return ["id":records[i].rpc.json,"result":["decision":decision.rawValue]]
    }
}
