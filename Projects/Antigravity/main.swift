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

// Antigravity PreToolUse adapter for the existing R53 Doti Mac 39 relay.
// Reuses the exact P20 321-byte frame and pinned R53Doti binary digest.
// When R53 Doti is not running (no relay socket), prints nothing (exit 0)
// so normal Antigravity approval behavior stays intact.
// Once a packet is delivered to the relay:
//   - allowOnce (65) -> {"decision":"allow", ...}
//   - deny (78)      -> {"decision":"deny", ...}
//   - timeout/error  -> {"decision":"deny", ...}

enum PublishOutcome {
    case unavailable
    case allowOnce
    case deny
    case failed
}

func emit(_ decision: String, reason: String) -> Never {
    let result: [String: Any] = ["decision": decision, "reason": reason]
    guard let data = try? JSONSerialization.data(withJSONObject: result) else { exit(2) }
    FileHandle.standardOutput.write(data)
    exit(0)
}

func noticePacket(_ event: [String: Any], raw: Data, text: NoticeText) -> Data? {
    guard let conv = event["conversationId"] as? String,
          (1...1024).contains(conv.utf8.count),
          let toolCall = event["toolCall"] as? [String: Any],
          let callId = toolCall["id"] as? String,
          (1...1024).contains(callId.utf8.count) else { return nil }
    // Bind full raw event (cwd, conversationId, toolCall, args) to a fresh nonce.
    let nonce = UUID().uuidString
    let hash = SHA256.hash(data: Data(nonce.utf8) + raw).map { String(format: "%02X", $0) }.joined()
    let header = String(hash.prefix(12)) + String(Int(Date().timeIntervalSince1970) + 25) + "P20" + String(hash.suffix(32))
    return Data(header.utf8) + text.fields
}

func publish(_ data: Data) -> PublishOutcome {
    let dir = "/private/tmp/r53-once39-\(getuid())"
    let path = dir + "/relay"
    var st = stat()
    guard lstat(dir, &st) == 0, st.st_uid == getuid(), st.st_mode & S_IFMT == S_IFDIR,
          st.st_mode & 0o777 == 0o700, lstat(path, &st) == 0,
          st.st_uid == getuid(), st.st_mode & S_IFMT == S_IFSOCK else {
        return .unavailable
    }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return .unavailable }
    defer { close(fd) }
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let size = MemoryLayout<sockaddr_un>.size
    addr.sun_len = UInt8(size)
    _ = withUnsafeMutableBytes(of: &addr.sun_path) { Data(path.utf8).copyBytes(to: $0) }
    guard fcntl(fd, F_SETNOSIGPIPE, 1) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0,
          withUnsafePointer(to: &addr, { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
              Darwin.connect(fd, $0, socklen_t(size))
          }}) == 0 else { return .unavailable }
    var pid: Int32 = 0
    var len = socklen_t(MemoryLayout<Int32>.size)
    var buffer = [CChar](repeating: 0, count: 4096)
    guard getsockopt(fd, 0, LOCAL_PEERPID, &pid, &len) == 0, pid > 1,
          proc_pidpath(pid, &buffer, 4096) > 0 else { return .unavailable }
    let executable = URL(fileURLWithPath: String(cString: buffer))
    guard verifyPeer(pid, executable) else {
        return .unavailable
    }
    guard data.withUnsafeBytes({ Darwin.write(fd, $0.baseAddress, $0.count) }) == data.count else {
        return .failed
    }
    let end = ProcessInfo.processInfo.systemUptime + 25
    var response = Data()
    while response.count < 33 {
        let ms = Int32((end - ProcessInfo.processInfo.systemUptime) * 1000)
        var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard ms > 0, poll(&event, 1, ms) > 0 else { return .failed }
        var bytes = [UInt8](repeating: 0, count: 34 - response.count)
        let n = read(fd, &bytes, bytes.count)
        guard n > 0 else { return .failed }
        response.append(contentsOf: bytes.prefix(n))
    }
    guard let notice = ProjectNotice(data), let status = response.last,
          notice.matches(response, status: status) else { return .failed }
    if status == 65 { return .allowOnce }
    if status == 78 { return .deny }
    return .failed
}

func run() {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    guard data.count <= 1048576,
          let event = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          event["hookEventName"] as? String == "PreToolUse",
          let toolCall = event["toolCall"] as? [String: Any],
          toolCall["name"] as? String == "run_command",
          let args = toolCall["args"] as? [String: Any],
          let command = args["CommandLine"] as? String,
          let path = event["cwd"] as? String, path.hasPrefix("/"), !path.utf8.contains(0)
    else { return }
    // Only allow safe, known run_command fields; never silently approve
    // sandbox bypasses, daemons, or unrecognized execution modifiers.
    let allowedArgs: Set<String> = [
        "CommandLine", "WaitMsBeforeAsync", "NotificationTimeoutSeconds",
        "toolSummary", "BypassSandbox", "IsDaemon"
    ]
    guard Set(args.keys).isSubset(of: allowedArgs) else { return }
    if let bypass = args["BypassSandbox"] {
        guard (bypass as? Bool) == false else { return }
    }
    if let daemon = args["IsDaemon"] {
        guard (daemon as? Bool) == false else { return }
    }
    let url = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    guard url.path == path, let root = try? Project(url) else { return }
    let suffix = SHA256.hash(data: Data(path.utf8)).prefix(4).map { String(format: "%02X", $0) }.joined()
    let name = NoticeText.compact(NoticeText.display(url.lastPathComponent), bytes: 42, chars: 14)
    let label = "AG-" + (name.isEmpty ? "Proje" : name) + " · " + suffix
    guard let text = NoticeText.single(project: label, input: ["command": command]),
          let packet = noticePacket(event, raw: data, text: text) else { return }
    switch publish(packet) {
    case .unavailable:
        // R53 Doti Mac app is not running; preserve normal Antigravity behavior.
        return
    case .allowOnce:
        guard (try? Project(url)) == root else {
            emit("deny", reason: "Proje klasörü değişti. Otomatik tekrar deneme.")
        }
        emit("allow", reason: "Garmin üzerinden tek seferlik onaylandı.")
    case .deny:
        emit("deny", reason: "Kullanıcı bu isteği Garmin üzerinden reddetti. Otomatik tekrar deneme.")
    case .failed:
        emit("deny", reason: "Geçerli saat onayı alınamadı. Bağlantı, eşzamanlı istek veya süre sınırını kontrol et.")
    }
}

run()
