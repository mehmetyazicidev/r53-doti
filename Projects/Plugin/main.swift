import Foundation
import Darwin
import CryptoKit
import Security

func verifyPeer(_ pid: Int32, _ executable: URL) -> Bool {
    guard executable.lastPathComponent == "R53Doti" else { return false }
    if !macDigest.isEmpty,
       let exeData = try? Data(contentsOf: executable),
       SHA256.hash(data: exeData).map({ String(format: "%02x", $0) }).joined() == macDigest {
        return true
    }
    guard !macTeamID.isEmpty else { return false }
    var code: SecCode?
    let attrs = [kSecGuestAttributePid: pid] as CFDictionary
    guard SecCodeCopyGuestWithAttributes(nil, attrs, [], &code) == errSecSuccess,
          let guest = code else { return false }
    var requirement: SecRequirement?
    let reqString = "anchor apple generic and identifier \"com.r53ajans.r53watch.match.mac\" and certificate leaf[subject.OU] = \"\(macTeamID)\"" as CFString
    guard SecRequirementCreateWithString(reqString, [], &requirement) == errSecSuccess,
          let req = requirement else { return false }
    return SecCodeCheckValidity(guest, [], req) == errSecSuccess
}

func deny(_ message:String) -> Never {
    let result:[String:Any]=["hookSpecificOutput":["hookEventName":"PermissionRequest",
        "decision":["behavior":"deny","message":message+" Otomatik tekrar deneme."]]]
    guard let data=try? JSONSerialization.data(withJSONObject:result) else {exit(2)}
    FileHandle.standardOutput.write(data)
    exit(0)
}

func notice(_ event:[String:Any], raw:Data, text:NoticeText) -> Data? {
    guard ["session_id","turn_id","tool_name"].allSatisfy({ key in
        guard let value=event[key] as? String else{return false}
        return (1...1024).contains(value.utf8.count)
    }) else{return nil}
    // Event includes project, session, turn, tool and complete input.
    // Bind those locally to a fresh per-invocation nonce. Never export the raw event.
    let nonce=UUID().uuidString
    let hash=SHA256.hash(data:Data(nonce.utf8)+raw).map{String(format:"%02X",$0)}.joined()
    let header=String(hash.prefix(12))+String(Int(Date().timeIntervalSince1970)+25)+"P20"+String(hash.suffix(32))
    return Data(header.utf8)+text.fields
}

func publish(_ data:Data) throws -> UInt8? {
    let dir = "/private/tmp/r53-once39-\(getuid())"
    let path = dir + "/relay"
    var st = stat()
    guard lstat(dir,&st)==0, st.st_uid==getuid(), st.st_mode & S_IFMT == S_IFDIR,
          st.st_mode & 0o777 == 0o700, lstat(path,&st)==0,
          st.st_uid==getuid(), st.st_mode & S_IFMT == S_IFSOCK else { return nil }
    let fd = socket(AF_UNIX,SOCK_STREAM,0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let size = MemoryLayout<sockaddr_un>.size
    addr.sun_len = UInt8(size)
    _ = withUnsafeMutableBytes(of:&addr.sun_path) { Data(path.utf8).copyBytes(to:$0) }
    guard fcntl(fd,F_SETNOSIGPIPE,1)==0, fcntl(fd,F_SETFL,O_NONBLOCK)==0,
          withUnsafePointer(to:&addr, { p in p.withMemoryRebound(to:sockaddr.self,capacity:1) {
              Darwin.connect(fd,$0,socklen_t(size))
          }}) == 0 else { return nil }
    var pid:Int32 = 0
    var len = socklen_t(MemoryLayout<Int32>.size)
    var buffer = [CChar](repeating:0,count:4096)
    guard getsockopt(fd,0,LOCAL_PEERPID,&pid,&len)==0, pid>1,
          proc_pidpath(pid,&buffer,4096)>0 else { return nil }
    let executable = URL(fileURLWithPath:String(cString:buffer))
    guard verifyPeer(pid, executable) else { return nil }
    guard data.withUnsafeBytes({ Darwin.write(fd,$0.baseAddress,$0.count) }) == data.count else{return nil}
    // Stream sockets may return partial frames. Never restart the time budget.
    let end=ProcessInfo.processInfo.systemUptime+25
    var response=Data()
    while response.count<33 {
        let ms=Int32((end-ProcessInfo.processInfo.systemUptime)*1000)
        var event=pollfd(fd:fd,events:Int16(POLLIN),revents:0)
        guard ms>0,poll(&event,1,ms)>0 else{return nil}
        var bytes=[UInt8](repeating:0,count:34-response.count)
        let n=read(fd,&bytes,bytes.count)
        guard n>0 else{return nil}
        response.append(contentsOf:bytes.prefix(n))
    }
    guard let notice=ProjectNotice(data),let status=response.last,
          notice.matches(response,status:status) else{return nil}
    return status
}

// Only explicit literal commands have a watch decision. All other requests
// return no hook decision and retain the user's regular Codex review.
func run(){
    let data=FileHandle.standardInput.readDataToEndOfFile()
    guard data.count<=1048576,
          let event=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
          event["hook_event_name"] as? String=="PermissionRequest",
          event["permission_mode"] as? String=="default",
          event["tool_name"] as? String=="Bash",
          var input=event["tool_input"] as? [String:Any],
          let path=event["cwd"] as? String,path.hasPrefix("/"),!path.utf8.contains(0)
    else{return}
    // Codex annotates explicit shell escalations. Keep the original event
    // bound to the request and validate the remaining fields as before.
    if let permission = input.removeValue(forKey: "sandbox_permissions") {
        guard permission as? String == "require_escalated" else { return }
    }
    let url=URL(fileURLWithPath:path,isDirectory:true).standardizedFileURL
    guard url.path==path,let root=try? Project(url) else{return}
    // Distinguish identically named folders without sending their paths.
    let suffix=SHA256.hash(data:Data(path.utf8)).prefix(4).map{String(format:"%02X",$0)}.joined()
    let name=NoticeText.compact(NoticeText.display(url.lastPathComponent),bytes:42,chars:14)
    let label="CX-"+(name.isEmpty ? "Proje":name)+" · "+suffix
    guard let text=NoticeText.single(project:label,input:input),
          let packet=notice(event,raw:data,text:text) else{return}
    let choice=try? publish(packet)
    if choice==78 {deny("Kullanıcı bu isteği Garmin üzerinden reddetti.")}
    guard choice==65, (try? Project(url))==root else {
        deny("Geçerli saat onayı alınamadı. Bağlantı, eşzamanlı istek veya süre sınırını kontrol et.")
    }
    let result=["hookSpecificOutput":["hookEventName":"PermissionRequest",
        "decision":["behavior":"allow"]]] as [String:Any]
    guard let output=try? JSONSerialization.data(withJSONObject:result) else {exit(2)}
    FileHandle.standardOutput.write(output)
}
run()
