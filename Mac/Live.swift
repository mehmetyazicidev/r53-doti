import AppKit
import SwiftUI
import CoreImage
import Combine

@MainActor final class Live:ObservableObject {
    nonisolated static let root=Bundle.main.bundleURL.appendingPathComponent("DisabledLab")
    @Published var task=""
    @Published var link="Bağlantı kapalı"
    @Published var qr:NSImage?
    @Published var paired=false
    @Published var active=false

    @Published var status=""
    @Published var output=""
    @Published var records=[Pending]()
    @Published var error:String?
    @Published var label:String?
    @Published var armed=false
    @Published var clock=ProcessInfo.processInfo.systemUptime
    private let bridge=Bridge()

    private var pipe:LocalPipe?
    @Published var projectStatus="Eklentiden izin isteği bekleniyor"

    @Published var projectReady=false
    @Published var recent=[String]()
    @Published var projectBusy=false
    @Published var hooks=HookInstaller.status()
    @Published var hookMessage=""

    private var conn:StdioConnection?
    private var core:DotiProtocol?
    private var run=UUID()
    private var now:Double {ProcessInfo.processInfo.systemUptime}
    init(){

        bridge.projectState={ [weak self] message in
            guard let self else{return}
            self.projectStatus=message
            self.recent.insert(Date().formatted(date:.omitted,time:.standard)+" · "+message,at:0)
            self.recent=Array(self.recent.prefix(12))
            self.projectBusy=self.bridge.busy
        }
        pipe=try? LocalPipe { [weak self] data,client in
            guard let self,!self.active else{client.finish();return}
            self.bridge.route(data,client)
        }
        if pipe==nil {projectStatus="Eklenti bağlantısı açılamadı. Saat kararı alınamaz."}
        bridge.state={ [weak self] msg,code in
            guard let self else{return}
            self.link=msg;self.paired=self.bridge.ready;self.projectReady=self.bridge.projectReady;self.qr=nil
            if !self.paired {self.armed=false;self.core?.disconnectWatch();self.label=nil}
            if let code,let f=CIFilter(name:"CIQRCodeGenerator"){
                f.setValue(Data(code.utf8),forKey:"inputMessage")
                if let image=f.outputImage?.transformed(by:CGAffineTransform(scaleX:6,y:6)),let cg=CIContext().createCGImage(image,from:image.extent){
                    self.qr=NSImage(cgImage:cg,size:NSSize(width:cg.width,height:cg.height))
                }
            }
        }
        bridge.decision={ [weak self] r,d in self?.answer(r,d,remote:true) }
    }
    func pair(){
        guard !active else{return}
        do{try bridge.connect()}catch{link="Yerel Wi-Fi bağlantısı kurulamadı"}
    }
    func close(){bridge.close()}
    func forget(){bridge.forget()}
    func refreshHooks(){hooks=HookInstaller.status()}
    func installCodex(){
        do {hookMessage=try HookInstaller.installCodex()}
        catch {hookMessage=error.localizedDescription}
        refreshHooks()
    }
    func installAntigravity(){
        do {hookMessage=try HookInstaller.installAntigravity()}
        catch {hookMessage=error.localizedDescription}
        refreshHooks()
    }
    func begin(){
        let body=task.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !active,!bridge.busy,paired,armed,!body.isEmpty,body.utf8.count<=32768 else{return}
        do{
            let c=try StdioConnection(selectedRoot:Self.root)
            run=UUID();let id=run;conn=c;active=true;output="";records=[];error=nil;status="Codex’e bağlanıyor"
            core=DotiProtocol(root:Self.root.path,project:"R53Watch",task:body,liveSession:true,liveWatchAuthorized:true)
            c.onFrame={ [weak self] frame in guard let self,self.run==id else{return};self.receive(frame) }
            c.onClose={ [weak self] message in guard let self,self.run==id else{return};self.finish(message)}
            try c.start()
            guard let m=core?.begin() else{throw GuardError.invalid}
            try c.send(m)
        }catch{finish("Codex veya proje kimliği doğrulanamadı.")}
    }
    private func receive(_ frame:Data){
        guard active,let conn,var p=core else{return}
        let messages=p.receive(frame,now:now)
        core=p
        do{
            for m in messages {
                if m["method"] as? String=="turn/start" {
                    guard p.effectiveReviewer=="user",p.liveWatchAuthorized,paired,armed,conn.rootUnchanged() else{finish("Kullanıcı incelemesi veya Garmin bağlantısı doğrulanamadı.");return}
                    status="Codex · kullanıcı incelemesi açık"
                }
                try conn.send(m)
            }
        }catch{finish("Codex bağlantısı kesildi.");return}
        refresh()
    }
    func tick(){clock=now;bridge.maintain();refresh()}
    private func refresh(){
        guard active,let p=core else{return}
        records=p.records;output=p.output;error=p.blockReason
        if records.contains(where:{!$0.resolved && $0.sent==nil && clock >= $0.localDeadline}) {
            finish("Karar süresi doldu. Görev izin verilmeden durduruldu.");return
        }
        if p.phase == .finished || p.phase == .failed {
            finish(p.blockReason ?? (p.phase == .finished ? "Görev tamamlandı":"Görev durdu"));return
        }
        if p.phase == .running {status="Codex çalışıyor · kullanıcı incelemesi açık"}
        if paired && armed && p.liveWatchAuthorized && conn?.rootUnchanged()==true {
            bridge.sync(records);label=bridge.code
        }
    }
    func answer(_ r:Pending,_ d:OwnerDecision,remote:Bool=false){
        guard active,var p=core,let conn,conn.rootUnchanged(),p.effectiveReviewer=="user" else{return}
        if remote {
            guard armed,paired,p.liveWatchAuthorized,(d == .acceptOnce || d == r.negativeChoice),p.watchAnswered(r.id,r.binding,now:now) else{return}
        }
        guard let reply=p.ownerChoice(r.id,r.binding,d,remote:remote,now:now) else{return}
        core=p
        do{try conn.send(reply);refresh()}catch{finish("Yanıt Codex’e iletilemedi.")}
    }
    func finish(_ message:String){
        run=UUID();bridge.finish();label=nil;armed=false;active=false
        status=message;core=nil;conn?.stop();conn=nil
    }
}

struct LiveView:View {
    @StateObject var m=Live()
    @State private var confirmForget=false
    let timer=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    var body:some View{
        HStack(spacing:0){
            ScrollView{
                VStack(alignment:.leading,spacing:18){
                    Label("R53 Doti",systemImage:"applewatch").font(.title.bold())
                    Label(m.link,systemImage:m.paired ? "checkmark.circle.fill":"iphone").foregroundStyle(m.paired ? Color.teal:.secondary)
                    if let qr=m.qr {
                        Image(nsImage:qr).interpolation(.none).resizable().scaledToFit().frame(width:220,height:220).padding(12).background(.white)
                        Text("iPhone’da R53 Doti’yi aç ve bu kodu tara.").font(.callout)
                    }
                    if m.link.contains("Garmin bekleniyor"){Text("R53 Doti’de Garmin saatini seç. Güncel R53 Doti saat uygulaması gerekli.")}
                    if m.link=="Bağlantı kapalı"{
                        Button("iPhone’u bağla"){m.pair()}.disabled(m.active)
                    }else{Button("Bağlantıyı kapat"){m.close()}}
                    if m.qr==nil {
                        Button("Eşleşmeyi unut",role:.destructive){confirmForget=true}.disabled(m.active)
                            .confirmationDialog("Kayıt silinsin mi? Yeni QR gerekir.",isPresented:$confirmForget){
                                Button("iPhone eşleşmesini sil",role:.destructive){m.forget()}
                            }
                    }
                    Divider()
                    Text("Codex sohbetleri").font(.headline)
                    Text("Tüm Codex projeleri").font(.headline)
                    Text("26 sabit salt okunur komut").font(.caption).textSelection(.enabled)
                    Text("Yalnız listedeki tam komutlar izin gerektirdiğinde saate gelir.").font(.callout)

                    Divider()
                    Text("Kayıtlı iPhone aynı yerel ağda otomatik bağlanır. Klasör adının yanındaki kod aynı adlı projeleri ayırır.").font(.callout)
                }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
            }.frame(width:300).background(.regularMaterial)
            Divider()
            ScrollView{
                VStack(alignment:.leading,spacing:16){
                    Text("Proje izinleri").font(.title.bold())
                    Label(m.projectReady ? "Saat ve iPhone tek onaya hazır" : "iPhone ve güncel R53 Doti saat uygulaması bekleniyor",systemImage:"iphone")
                    Text(m.projectStatus).font(.headline).textSelection(.enabled)
                    Text("Etkin eklenti 25 saniye bekler. Saat onayı yalnız gösterilen komuta bir kez izin verir. Diğer istekleri Codex inceler. Ret veya yanıtsızlık isteği engeller.").font(.callout).foregroundStyle(.secondary)
                    if !m.recent.isEmpty {
                        DisclosureGroup("Son iletimler") {
                            ForEach(m.recent.indices,id: \.self){i in Text(m.recent[i]).font(.caption).frame(maxWidth:.infinity,alignment:.leading)}
                        }
                    }
                    Text("Kendi Codex sohbetinde çalışmaya devam et. Buradan yeni görev başlatılmaz.").font(.callout)
                    Divider()
                    VStack(alignment:.leading,spacing:10){
                        Text("Araç bağlantısı (Tek tık kurulum)").font(.headline)
                        HStack(spacing:12){
                            VStack(alignment:.leading,spacing:4){
                                Label("Codex",systemImage:m.hooks.codexConnected ? "checkmark.circle.fill":"circle")
                                    .foregroundStyle(m.hooks.codexConnected ? Color.teal:.primary)
                                Text(m.hooks.codexDetail).font(.caption).foregroundStyle(.secondary)
                                Button(m.hooks.codexConnected ? "Codex’i yenile":"Codex’e bağla"){m.installCodex()}
                                    .disabled(!m.hooks.bundledAvailable)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                            VStack(alignment:.leading,spacing:4){
                                Label("Antigravity",systemImage:m.hooks.agyConnected ? "checkmark.circle.fill":"circle")
                                    .foregroundStyle(m.hooks.agyConnected ? Color.teal:.primary)
                                Text(m.hooks.agyDetail).font(.caption).foregroundStyle(.secondary)
                                Button(m.hooks.agyConnected ? "Antigravity’yi yenile":"Antigravity’ye bağla"){m.installAntigravity()}
                                    .disabled(!m.hooks.bundledAvailable)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }
                        if !m.hookMessage.isEmpty {
                            Text(m.hookMessage).font(.caption).foregroundStyle(Color.teal).textSelection(.enabled)
                        }
                        Text("Ayar dosyaları değiştirilmeden önce otomatik yedeklenir. Kancalar bu uygulamayla aynı pakettedir.").font(.caption2).foregroundStyle(.secondary)
                    }.padding(14).background(.quaternary.opacity(0.4),in:RoundedRectangle(cornerRadius:12))
                }.padding(25).frame(maxWidth:.infinity,alignment:.leading)
            }.frame(minWidth:510)
        }.frame(minHeight:590).onAppear{m.refreshHooks();m.pair()}.onReceive(timer){_ in m.tick()}.onDisappear{m.finish("Kapalı");m.close()}
    }
}
@main struct Doti:App{
    var body:some Scene{Window("R53 Doti · Proje izinleri",id:"live"){LiveView()}.defaultSize(width:970,height:685)}
}
