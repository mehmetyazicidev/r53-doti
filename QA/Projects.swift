import Foundation
@main enum ProjectTests {
 static func main(){
    let now=Int(Date().timeIntervalSince1970)
    let id="123456789ABCDEF0123456789ABCDEF0"
    let text=NoticeText.single(project:"Test · 11223344",input:["command":"/bin/ls"])!
    func frame(_ end:Int,_ token:String,_ tag:String="P20")->Data{
        Data(("ABCDEFFEDCBA"+String(end)+tag+token).utf8)+text.fields
    }
    let raw=frame(now+23,id)
    let notice=ProjectNotice(raw)!
    var projects = ProjectInbox()
    precondition(projects.receive(raw)?.token == id)
    let nextID = "F23456789ABCDEF0123456789ABCDEF0"
    let next = frame(now + 23, nextID)
    precondition(projects.receive(frame(now - 1, nextID)) == nil)
    precondition(projects.current?.token == id)
    // The old request is still valid on the phone when the Mac cancels it.
    precondition(projects.receive(next)?.token == nextID)
    precondition(projects.receive(raw) == nil && projects.receive(next) == nil)
    projects.finish(id)
    precondition(projects.current?.token == nextID)
    var answer: [String: Any] = ["kind":"projectAnswer", "v":20, "id":id,
                                 "code":notice.code, "expires":now+23, "choice":"allowOnce"]
    precondition(projects.current?.answer(answer) == nil)
    answer["id"] = nextID
    precondition(projects.current?.answer(answer) == 65)
    projects.finish(nextID)
    precondition(projects.current == nil && projects.receive(next) == nil)
    print("CANCEL_REPLACE_OK")
    precondition(notice.text.project=="Test · 11223344" && notice.text.summary=="/bin/ls")
    precondition(ProjectNotice(frame(now+20,id,"P19"))==nil)
    for bad in ["ls","/bin/ls -a","/bin/pwd\n","/bin/pwd; echo test","python3","/bin/pwd\u{0}"] {
        precondition(NoticeText.single(project:"Test",input:["command":bad])==nil)
    }
    precondition(!notice.matches(Data((id+"C").utf8),status:67))
    precondition(ProjectNotice(frame(now-1,id))==nil && ProjectNotice(frame(now+30,id))==nil)
    precondition(ProjectNotice(frame(now+20,Request.empty))==nil && ProjectNotice(frame(now+20,id,"U0O"))==nil)
    precondition(ProjectNotice(Data(raw.dropLast()))==nil)
    var inbox=Inbox()
    precondition(Request(Data(raw.prefix(57)),&inbox)==nil)
    for (choice,b) in [("deny",78),("allowOnce",65),("seen",87)]{
        let p:[String:Any]=["kind":"projectAnswer","v":20,"id":id,"code":notice.code,"expires":now+23,"choice":choice]
        precondition(notice.answer(p)==UInt8(b))
        for (key,value) in [("id",Request.empty as Any),("choice","yes"),("choice","defer"),("v",14),("v",19),("choice","continueReview"),("expires",now+22),("code","000000000000"),("extra",1)] {
            var altered=p;altered[key]=value;precondition(notice.answer(altered)==nil)
        }
    }
    precondition(!notice.matches(Data((id+"Y").utf8),status:89))
    precondition(!notice.matches(Data((Request.empty+"C").utf8),status:67))
    let probe=OnceProbe()
    var ready=probe.packet
    precondition(!probe.matches(ready))
    ready["kind"]="onceReady";precondition(probe.matches(ready))
    let retry=OnceProbe(retry:true)
    precondition(retry.lifetime==8 && retry.id != probe.id && !retry.matches(ready))
    var reply=retry.packet
    reply["kind"]="onceReady"
    precondition(retry.matches(reply) && !probe.matches(reply))
    for key in ["id","v","kind","expires"] {
        var incomplete=reply
        incomplete.removeValue(forKey:key)
        precondition(!retry.matches(incomplete))
    }
    reply["expires"]=retry.expires-1
    precondition(!retry.matches(reply))
    ready["id"]=id;precondition(!probe.matches(ready))
    print("ONCE_WIRE_OK")
 }
}
