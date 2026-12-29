import Foundation
import Darwin

final class HookClient {
    let fd:Int32
    private var source: DispatchSourceRead?
    private var input=Data()
    private var delivered=false
    var closed:(()->Void)?
    init(_ fd:Int32){ self.fd=fd }
    func start(_ deliver:@escaping (Data,HookClient)->Void) {
        let fd=self.fd
        _ = fcntl(fd,F_SETFL,O_NONBLOCK)
        _ = fcntl(fd,F_SETNOSIGPIPE,1)
        let src=DispatchSource.makeReadSource(fileDescriptor:fd,queue:.main)
        source=src
        src.setCancelHandler { Darwin.close(fd) }
        src.setEventHandler { [weak self] in
            guard let self, self.source != nil else {return}
            var buf=[UInt8](repeating:0,count:NoticeText.size+1)
            let n=read(fd,&buf,buf.count)
            if n<0 && errno==EAGAIN {return}
            guard n>0,!self.delivered,self.input.count+n<=NoticeText.size else {self.finish();return}
            self.input.append(contentsOf:buf.prefix(n))
            if self.input.count==NoticeText.size {
                self.delivered=true
                deliver(self.input,self)
            }
        }
        src.resume()
        DispatchQueue.main.asyncAfter(deadline:.now()+26){ [weak self] in self?.finish() }
    }
    func respond(_ data:Data) -> Bool {
        guard source != nil, delivered else{return false}
        defer {finish()}
        return data.withUnsafeBytes { Darwin.write(fd,$0.baseAddress,$0.count) } == data.count
    }
    func finish() {
        guard let src=source else {return}
        source=nil
        src.cancel()
        let callback=closed;closed=nil;callback?()
    }
    deinit {source?.cancel()}
}

final class LocalPipe {
    private let source:DispatchSourceRead
    private var clients=[Int32:HookClient]()
    init(deliver:@escaping (Data,HookClient)->Void) throws {
        let dir="/private/tmp/r53-once39-\(getuid())"
        var st=stat()
        guard (mkdir(dir,0o700)==0 || errno==EEXIST),lstat(dir,&st)==0,
              st.st_uid==getuid(),st.st_mode&S_IFMT==S_IFDIR,st.st_mode&0o077==0 else {throw CocoaError(.fileWriteNoPermission)}
        let lock=open(dir,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
        guard lock>=0 else {throw CocoaError(.fileReadUnknown)}
        let fd=socket(AF_UNIX,SOCK_STREAM,0)
        var ok=false
        defer {if !ok {close(lock);close(fd)}}
        guard fd>=0,flock(lock,LOCK_EX|LOCK_NB)==0 else {throw CocoaError(.fileLocking)}
        let path=dir+"/relay"
        if lstat(path,&st)==0 {
            guard st.st_uid==getuid(),st.st_mode&S_IFMT==S_IFSOCK,unlink(path)==0 else {throw CocoaError(.fileWriteUnknown)}
        }
        var address=sockaddr_un()
        address.sun_family=sa_family_t(AF_UNIX)
        let size=MemoryLayout<sockaddr_un>.size
        address.sun_len=UInt8(size)
        _=withUnsafeMutableBytes(of:&address.sun_path){Data(path.utf8).copyBytes(to:$0)}
        let result=withUnsafePointer(to:&address){ $0.withMemoryRebound(to:sockaddr.self,capacity:1){ Darwin.bind(fd,$0,socklen_t(size)) } }
        guard result==0,listen(fd,8)==0,fcntl(fd,F_SETFL,O_NONBLOCK)==0 else {throw CocoaError(.fileWriteUnknown)}
        source=DispatchSource.makeReadSource(fileDescriptor:fd,queue:.main)
        source.setEventHandler { [weak self] in
            guard let self else {return}
            let id=Darwin.accept(fd,nil,nil)
            guard id>=0 else {return}
            guard self.clients.count<8 else {close(id);return}
            let client=HookClient(id)
            self.clients[id]=client
            client.closed={ [weak self] in self?.clients[id]=nil }
            client.start(deliver)
        }
        source.setCancelHandler {close(fd);unlink(path);close(lock)}
        ok=true
        source.resume()
    }
    deinit {source.cancel()}
}
