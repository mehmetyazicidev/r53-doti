import Foundation
import Network
import Security

// A connection survives individual Codex turns. Each reply is bound to just
// one live server request and a single authenticated phone connection.
final class Bridge {
    private var listener:NWListener?
    private var pending=[ObjectIdentifier:NWConnection]()
    private var peer:NWConnection?
    private var inbox=Inbox()
    private var offered=Set<Data>()
    private var current:(Pending,Request)?
    private(set) var ready=false
    var state: (String,String?)->Void={_,_ in}
    var decision:(Pending,OwnerDecision)->Void={_,_ in}
    var code:String? {current?.1.ticket.code}
    private var uptime:Double {ProcessInfo.processInfo.systemUptime}
    private var project:(ProjectNotice,HookClient)?
    private var projectViaBLE=false
    private(set) var projectReady=false
    private var ble:BLEPeripheral?
    private var bleSecret:Data?
    private var bleReady=false
    private var bleProjectReady=false
    private var watchConfirmed=false
    var projectState:(String)->Void={_ in}
    var busy:Bool {project != nil}
    private var seenProjects=[String:Int]()
    private func effectiveProjectReady()->Bool {
        (peer != nil && projectReady) || (bleReady && bleProjectReady)
    }
    private func publishState(){
        if peer != nil {
            state(ready ? "iPhone bağlı · Garmin hazır":"iPhone bağlı · Garmin bekleniyor",nil)
        } else if bleReady {
            state(bleProjectReady ? "iPhone bağlı (BLE) · Garmin hazır":"iPhone bağlı (BLE) · Garmin bekleniyor",nil)
        } else if listener != nil, let saved {
            _ = saved
            state("Kayıtlı iPhone bekleniyor",nil)
        }
    }
    private func ensureBLE(_ secret:Data){
        if bleSecret == secret, ble != nil { return }
        ble?.stop()
        ble=nil
        bleSecret=nil
        bleReady=false
        bleProjectReady=false
        guard let wire=BLEWire(secret:secret) else { return }
        let p=BLEPeripheral(wire:wire)
        p.onConnectionChanged={ [weak self] connected in
            guard let self else { return }
            self.bleReady=connected
            if !connected {
                self.bleProjectReady=false
                if self.projectViaBLE { self.project?.1.finish() }
            }
            self.publishState()
        }
        p.onReadyState={ [weak self] st in
            guard let self else { return }
            self.bleProjectReady = (st == 84)
            if !self.bleProjectReady && self.projectViaBLE && !self.projectReady {
                self.project?.1.finish()
            }
            self.publishState()
        }
        p.onStatus={ [weak self] token,st in
            guard let self else { return }
            _ = self.projectReply(Data(token.utf8)+Data([st]))
        }
        p.onUnavailable={ [weak self] token in
            guard let self, self.projectViaBLE, self.project?.0.token == token else { return }
            self.project?.1.finish()
        }
        bleSecret=secret
        ble=p
        p.start()
    }
    private func stopBLE(){
        ble?.stop()
        ble=nil
        bleSecret=nil
        bleReady=false
        bleProjectReady=false
    }
    func route(_ bytes:Data,_ client:HookClient) {
        guard let n=ProjectNotice(bytes) else{client.finish();return}
        let title=n.text.project+" · "+n.text.summary+" · "+n.code.prefix(6)
        seenProjects=seenProjects.filter{$0.value>Int(Date().timeIntervalSince1970)}
        let useWifi = (peer != nil && projectReady)
        let useBLE = (!useWifi && bleReady && bleProjectReady)
        guard (useWifi || useBLE),current==nil,project==nil,
              seenProjects.count<64,seenProjects[n.token]==nil else {
            projectState(title+" · Saat onayı alınamadı");client.finish();return
        }
        seenProjects[n.token]=n.expires
        watchConfirmed=false
        projectViaBLE=useBLE
        project=(n,client)
        let previous=client.closed
        client.closed={ [weak self] in
            previous?()
            if self?.project?.0.token==n.token {self?.project=nil;self?.projectViaBLE=false;self?.projectState(title+" · Saat onayı alınamadı")}
        }
        if useWifi {
            projectState(title+" · iPhone’a gönderiliyor (Wi-Fi)")
            write(bytes)
        } else {
            projectState(title+" · iPhone’a gönderiliyor (BLE)")
            guard let ble, ble.send(raw:bytes,token:n.token,expires:n.expires) else {
                project=nil;projectViaBLE=false
                projectState(title+" · Saat onayı alınamadı");client.finish();return
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(n.expires-Int(Date().timeIntervalSince1970))){[weak self] in
            if self?.project?.0.token==n.token {client.finish()}
        }
    }
    private func projectReply(_ data:Data)->Bool {
        guard let (n,client)=project,let b=data.last,n.matches(data,status:b) else{return false}
        let title=n.text.project+" · "+n.text.summary+" · "+n.code.prefix(6)
        switch b {
        case 80:projectState(title+" · iPhone aldı")
        case 83:if !watchConfirmed {projectState(title+" · iPhone aldı · Garmin SDK kabul etti")}
        case 87:watchConfirmed=true;projectState(title+" · iPhone ve saat aldı")
        case 65,78:
            project=nil
            let sent=client.respond(data)
            let message=b==65 ? "Saat onayı eklentiye iletildi · Sonucu Mac’te kontrol et" : "Saatten ret eklentiye iletildi"
            projectState(title+" · "+(sent ? message : "İstek kapandı"))
        default:client.finish()
        }
        return true
    }
    private var enabled=false
    private var saved:LocalLink?
    private var listeningIP:String?
    private var retryAt:Double=0
    func forget(){
        stopBLE()
        close()
        guard LocalLink.forget() else {state("Anahtar Zinciri kaydı silinemedi",nil);return}
        saved=nil
        do {try connect()} catch {state("Yerel ağ bekleniyor",nil)}
    }
    func maintain(){
        guard enabled,peer==nil,uptime>=retryAt else{return}
        if listener != nil, listeningIP==NetworkAddress.primary(){return}
        retryAt=uptime+5
        do {try connect()} catch {state("Yerel ağ veya Anahtar Zinciri bekleniyor",nil)}
    }
    func connect()throws {
        close(keepBLE:true)
        enabled=true
        saved=try LocalLink.load()
        if let saved { ensureBLE(saved.secret) }
        guard let ip=NetworkAddress.primary() else{throw GuardError.invalid}
        listeningIP=ip
        let link:LocalLink
        if let saved {
            guard let updated=LocalLink(saved.encoded.replacingOccurrences(of:"|"+saved.address+"|",with:"|"+ip+"|")) else{throw GuardError.invalid}
            link=updated
        } else {
            var bytes=[UInt8](repeating:0,count:32)
            guard SecRandomCopyBytes(kSecRandomDefault,32,&bytes)==errSecSuccess,
                  let fresh=LocalLink("R53v10|"+ip+"|"+String(UInt16.random(in:49152...65535))+"|"+Data(bytes).base64EncodedString()) else{throw GuardError.invalid}
            link=fresh
        }
        let config=link.parameters()
        config.requiredLocalEndpoint = .hostPort(host:.ipv4(link.ip),port:link.port)
        let l=try NWListener(using:config)
        listener=l
        l.service=NWListener.Service(name:link.serviceName,type:LocalLink.serviceType)
        l.stateUpdateHandler={ [weak self,weak l] next in
            guard let self,let l,self.listener===l else{return}
            switch next {
            case .ready:
                if self.saved != nil {self.state("Kayıtlı iPhone bekleniyor",nil)}
                else {self.state("İlk eşleşme için iPhone ile tara",link.encoded)}
            case .failed:self.lost()
            default:break
            }
        }
        l.newConnectionHandler={ [weak self,weak l] c in
            guard let self,let l,self.listener===l,self.pending.count<4 else{c.cancel();return}
            self.accept(c,link)
        }
        l.start(queue:.main)
        DispatchQueue.main.asyncAfter(deadline:.now()+300){[weak self,weak l] in
            if let self,let l,self.listener===l,self.saved==nil {self.close()}
        }
    }
    private func accept(_ c:NWConnection,_ link:LocalLink){
        let key=ObjectIdentifier(c)
        pending[key]=c
        c.stateUpdateHandler={ [weak self,weak c] next in
            guard let self,let c else{return}
            switch next{
            case .ready:
                guard self.pending.removeValue(forKey:key) != nil,LocalLink.paired(c) else{c.cancel();return}
                if self.saved==nil && !link.remember() {
                    c.cancel();self.close();self.state("Anahtar Zinciri kaydı başarısız",nil);return
                }
                // Replace a stale half-open socket when the already-paired iPhone reconnects
                // after lock screen suspension (only if no decision is actively in flight).
                if let old=self.peer {
                    guard self.current==nil,self.project==nil else {c.cancel();return}
                    self.peer=nil
                    old.cancel()
                    self.ready=false
                    self.projectReady=false
                }
                self.saved=link
                self.peer=c
                self.ensureBLE(link.secret)
                // Keep the PSK-authenticated listener active so a returning iPhone
                // can reconnect immediately after lock screen suspension.
                for other in self.pending.values {other.cancel()}
                self.pending.removeAll()
                self.state("iPhone bağlı · Garmin bekleniyor",nil)
                self.write(Data([LocalLink.hello]));self.read(c)
            case .failed,.cancelled,.waiting:
                self.pending[key]=nil
                if self.peer===c {self.lost()} else {c.cancel()}
            default:break
            }
        }
        c.start(queue:.main)
        DispatchQueue.main.asyncAfter(deadline:.now()+8){[weak self,weak c] in
            if let self,let c,self.pending.removeValue(forKey:key) != nil {c.cancel()}
        }
    }
    private func write(_ bytes:Data){
        peer?.send(content:bytes,completion:.contentProcessed{[weak self,weak c=peer] error in
            if error != nil,let self,let c,self.peer===c {self.lost()}
        })
    }
    private func read(_ c:NWConnection){
        c.receive(minimumIncompleteLength:33,maximumLength:33){[weak self,weak c] d,_,done,error in
            guard let self,let c,self.peer===c else{return}
            guard !done,error==nil,let d,d.count==33 else{self.lost();return}
            if d.prefix(32)==Data(Request.empty.utf8) {
                guard d.last==71 || d.last==76 || d.last==84 else{self.lost();return}
                self.projectReady=d.last==84;self.ready=d.last==71 || self.projectReady
                if !self.ready {self.current=nil;self.project?.1.finish()}
                self.state(self.ready ? "iPhone bağlı · Garmin hazır":"iPhone bağlı · Garmin bekleniyor",nil)
            }else if !self.projectReply(d),let (record,ticket)=self.current,self.ready,ticket.matches(d),self.uptime<record.remoteDeadline {
                self.current=nil
                if d.last==89 || d.last==78 {self.decision(record,d.last==89 ? .acceptOnce:record.negativeChoice)}
            }
            if self.peer===c {self.read(c)}
        }
    }
    func sync(_ records:[Pending]){
        if let (old,t)=current, !t.valid() || uptime>=old.remoteDeadline || !records.contains(where:{$0.id==old.id && $0.binding==old.binding && !$0.resolved && $0.sent==nil}) {current=nil}
        guard ready,current==nil,peer != nil,let r=records.first(where:{$0.remoteEligible && !$0.resolved && $0.sent==nil && !offered.contains($0.id) && $0.remoteDeadline>uptime+1}),
              let action=Ticket.commands.first(where:{$0.value==r.watchCommand})?.key else{return}
        let token=r.id.map{String(format:"%02X",$0)}.joined()
        let label=r.binding.prefix(6).map{String(format:"%02X",$0)}.joined()
        let deadline=Int(Date().timeIntervalSince1970+min(25,r.remoteDeadline-uptime))
        let bytes=Data((label+String(deadline)+"C"+action+"R"+token).utf8)
        guard let request=Request(bytes,&inbox),request.live else{return}
        offered.insert(r.id);current=(r,request);write(bytes)
    }
    func finish(){current=nil;offered.removeAll()}
    private func lost(){
        close(keepBLE:true)
        enabled=true
        retryAt=uptime+3
        if bleReady {
            publishState()
        } else {
            state("Yeniden bağlanılıyor",nil)
        }
    }
    func close(keepBLE:Bool=false){
        enabled=false
        if !keepBLE { stopBLE() }
        if !projectViaBLE || !keepBLE { project?.1.finish() }
        projectReady=false
        ready=false;current=nil
        let c=peer;peer=nil;c?.cancel()
        listener?.cancel();listener=nil
        for c in pending.values {c.cancel()}
        pending.removeAll()
        if keepBLE && bleReady {
            publishState()
        } else {
            state("Bağlantı kapalı",nil)
        }
    }
}
