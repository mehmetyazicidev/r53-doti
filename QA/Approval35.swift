// swiftc -D DOTI_NATIVE_ROUTE_TEST Mac/NativeProtocol.swift QA/Approval35.swift -o Build/approval-tests
import Foundation
enum Live {static let root=URL(fileURLWithPath:"/fixture/r53")}
@main enum Approval35 {
 static func main() {
 let root=Live.root.path,cmd="/usr/bin/xcode-select -p"
 let argv=cmd.components(separatedBy:" ")
 let raw="/bin/zsh -lc '\(cmd)'"
 let actions=[["type":"unknown","command":cmd]]
 let rule=["acceptWithExecpolicyAmendment":["execpolicy_amendment":argv]]
 let choices:[Any]=["accept",rule,"cancel"]
 func sample(_ change:JSONObject=[:],priorChange:JSONObject=[:])->DotiProtocol{
 var c=DotiProtocol(root:root,project:"R53Watch",task:"fixture",liveSession:true,liveWatchAuthorized:true)
 c.phase = .running;c.thread="t";c.session="t";c.turn="u";c.effectiveReviewer="user"
 let prior:JSONObject=["id":"i","type":"commandExecution","status":"inProgress","command":raw,"commandActions":actions,"cwd":root,"source":"agent"]
 c.notify("item/started",["threadId":"t","turnId":"u","item":prior.merging(priorChange){_,v in v}])
 let request:JSONObject=["kind":"command","environmentId":"local","threadId":"t","turnId":"u","itemId":"i","cwd":root,"command":raw,"commandActions":actions,"startedAtMs":Int64(Date().timeIntervalSince1970*1000),"availableDecisions":choices,"proposedExecpolicyAmendment":argv]
 let frame:JSONObject=["id":9,"method":"item/commandExecution/requestApproval","params":request.merging(change){_,v in v}]
 _=c.receive(try! JSONSerialization.data(withJSONObject:frame),now:1)
 return c
 }
 for decision in [OwnerDecision.acceptOnce,.cancel,.decline] {
 var c=sample();let r=c.records[0]
 precondition(r.remoteEligible && r.watchCommand==cmd && r.negativeChoice == .cancel)
 precondition(c.watchAnswered(r.id,r.binding,now:2))
 let result=c.ownerChoice(r.id,r.binding,decision,remote:true,now:3)
 if decision == .decline {precondition(result==nil);continue}
 precondition(result?["result"] as? [String:String]==["decision":decision.rawValue])
 precondition(c.ownerChoice(r.id,r.binding,decision,remote:true,now:4)==nil)
 if decision == .cancel {
    c.notify("turn/completed",["threadId":"t","turn":["id":"u","status":"interrupted"]])
    precondition(c.records[0].outcome=="canceled")
    precondition(c.records[0].resultLabel("canceled")=="Saat · Görev iptal edildi")
 } else {
    c.notify("item/completed",["threadId":"t","turnId":"u","item":["type":"commandExecution","id":"i","command":raw,"cwd":root,"exitCode":0,"status":"completed"]])
    precondition(c.records[0].outcome=="completed")
    precondition(c.records[0].resultLabel("completed").hasPrefix("Saat · "))
 }
 }
 let bad:[JSONObject]=[["cwd":"/tmp"],["threadId":"x"],["environmentId":"other"],["startedAtMs":0],["additionalPermissions":["x"]],["networkApprovalContext":["x"]],["proposedExecpolicyAmendment":["wrong"]],["availableDecisions":["accept",rule,rule,"cancel"] as [Any]],["availableDecisions":["accept",rule] as [Any]],["commandActions":[]],["command":raw+" extra"],["availableDecisions":["accept",["other":true],"decline"] as [Any]]]
 for b in bad {precondition(sample(b).records.first?.remoteEligible != true)}
 for b:JSONObject in [["commandActions":[]],["source":"plugin"],["command":cmd],["cwd":"/tmp"]] {precondition(sample(priorChange:b).records.first?.remoteEligible != true)}
 var expired=sample();let r=expired.records[0]
 precondition(!expired.watchAnswered(r.id,r.binding,now:27))
 var lost=sample();lost.disconnectWatch();let l=lost.records[0]
 precondition(!lost.watchAnswered(l.id,l.binding,now:2))
 let both=sample(["availableDecisions":["accept","decline","cancel"],"proposedExecpolicyAmendment":NSNull()])
 precondition(both.records.first?.negativeChoice == .decline)
 print("Approval35 OK")
 }
}
