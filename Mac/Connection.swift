import Foundation
import AppKit
import CryptoKit

struct JSONLFramer {
    private var buffer=Data()
    let cap=DotiProtocol.maxFrame
    mutating func append(_ chunk:Data)throws->[Data]{
        guard chunk.count<=cap,buffer.count+chunk.count<=cap else{throw GuardError.invalid}
        buffer.append(chunk);var out=[Data]()
        while let nl=buffer.firstIndex(of:10){
            let line=Data(buffer[..<nl]);buffer.removeSubrange(...nl)
            guard !line.isEmpty,line.count<=cap else{throw GuardError.invalid};out.append(line)
        }
        return out
    }
}
protocol DotiConnection:AnyObject {
    var onFrame:((Data)->Void)? {get set}
    var onClose:((String)->Void)? {get set}
    func start()throws
    func send(_ json:JSONObject)throws
    func stop()
}
#if DOTI_LIVE_REVIEWED
import Security
struct RootIdentity:Equatable {
    let device:UInt64,inode:UInt64
    static func capture(_ url:URL)throws->Self {
        guard url.isFileURL,url.resolvingSymlinksInPath().standardizedFileURL==url else{throw GuardError.invalid}
        let a=try FileManager.default.attributesOfItem(atPath:url.path)
        guard a[.type] as? FileAttributeType == .typeDirectory,
            let device=a[.systemNumber] as? NSNumber,let inode=a[.systemFileNumber] as? NSNumber else{throw GuardError.invalid}
        return Self(device:device.uint64Value,inode:inode.uint64Value)
    }
}
enum VerifiedExecutable {
    // Local reviewed installation only; upgrading CLI deliberately invalidates this pin.
    static let url=URL(fileURLWithPath:"/opt/homebrew/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-arm64/vendor/aarch64-apple-darwin/bin/codex")
    static let version="0.180.0"
    static let digest="80203a1d83c9e8ec14ae4089f33adc3cd0d9df1007498cb129f14b2fe811316c"
    static func matches(_ url:URL,expectedDigest:String)throws->Bool {
        guard url==Self.url,url.isFileURL,url.resolvingSymlinksInPath()==url else{return false}
        let attrs=try FileManager.default.attributesOfItem(atPath:url.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular,let size=attrs[.size] as? NSNumber,size.int64Value>0,size.int64Value<500_000_000,let permissions=attrs[.posixPermissions] as? NSNumber,permissions.intValue & 0o022 == 0,expectedDigest==Self.digest else{return false}
        let digest=SHA256.hash(data:try Data(contentsOf:url,options:[.mappedIfSafe])).map{String(format:"%02x",$0)}.joined()
        guard digest==expectedDigest else{return false}
        var code:SecStaticCode?,requirement:SecRequirement?
        let rule="identifier codex and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13] and certificate leaf[subject.OU] = \"2DC432GLL2\""
        guard SecStaticCodeCreateWithPath(url as CFURL,SecCSFlags(),&code)==errSecSuccess,let code,
              SecRequirementCreateWithString(rule as CFString,SecCSFlags(),&requirement)==errSecSuccess,let requirement else{return false}
        return SecStaticCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSStrictValidate|kSecCSCheckAllArchitectures),requirement)==errSecSuccess
    }
}
final class StdioConnection:DotiConnection {
    var onFrame:((Data)->Void)?,onClose:((String)->Void)?
    private let process=Process(), input=Pipe(), output=Pipe()
    private var framer=JSONLFramer()
    private var closed=false
    private let selectedRoot:URL, rootIdentity:RootIdentity
    init(selectedRoot:URL)throws{
        self.selectedRoot=selectedRoot;rootIdentity=try RootIdentity.capture(selectedRoot)
    }
    func rootUnchanged()->Bool {(try? RootIdentity.capture(selectedRoot))==rootIdentity}
    func start()throws {
        guard rootUnchanged(),try VerifiedExecutable.matches(VerifiedExecutable.url,expectedDigest:VerifiedExecutable.digest) else{throw GuardError.invalid}
        process.executableURL=VerifiedExecutable.url; process.arguments=["app-server","--listen","stdio://"]
        process.currentDirectoryURL=selectedRoot
        process.standardInput=input;process.standardOutput=output;process.standardError=FileHandle.nullDevice
        // Do not alter inherited account/environment/policy/config; no policy flags.
        output.fileHandleForReading.readabilityHandler={[weak self] handle in
            let data=handle.availableData
            DispatchQueue.main.async {
                guard let self,!self.closed else{return}
                if data.isEmpty{self.stop();return}
                do{for frame in try self.framer.append(data){self.onFrame?(frame)}}catch{self.stop()}
            }
        }
        process.terminationHandler={[weak self] _ in DispatchQueue.main.async{self?.stop()}}
        try process.run()
    }
    func send(_ json:JSONObject)throws{
        guard !closed,process.isRunning,rootUnchanged(),JSONSerialization.isValidJSONObject(json) else{throw GuardError.invalid}
        var d=try JSONSerialization.data(withJSONObject:json);guard d.count<=DotiProtocol.maxFrame else{throw GuardError.invalid};d.append(10)
        try input.fileHandleForWriting.write(contentsOf:d)
    }
    func stop(){guard !closed else{return};closed=true;output.fileHandleForReading.readabilityHandler=nil
        try? input.fileHandleForWriting.close(); if process.isRunning{process.terminate()};onClose?("App Server bağlantısı kapandı")}
}
#endif
