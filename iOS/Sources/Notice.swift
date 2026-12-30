import SwiftUI
import VisionKit
import Network
import AVFoundation

@MainActor final class Notices: ObservableObject {
    var forward: ((Request) -> Void)?
    @Published private(set) var pending:Request?
    func complete(_ request:Request,_ reply:Data?=nil) {
        guard let c=connection,greeted,pending?.token==request.token else{return}
        pending=nil
        last=""
        let frame=reply ?? Data((request.token+"X").utf8)
        guard request.matches(frame) else{return}
        c.send(content:frame,completion:.contentProcessed { [weak c] error in
            if error != nil { c?.cancel() }
        })
    }
    var projectForward:((ProjectNotice)->Void)?
    private var projects = ProjectInbox()
    private var projectBLENonce: Data?
    var project: ProjectNotice? { projects.current }
    func projectStatus(_ notice:ProjectNotice,_ status:UInt8) {
        guard project?.token==notice.token,notice.valid else{return}
        let frame=Data(notice.token.utf8)+Data([status])
        guard notice.matches(frame,status:status) else{return}
        let bleNonce=projectBLENonce
        if [78,65,70].contains(status) {
            projects.finish(notice.token)
            projectBLENonce=nil
        }
        if greeted,let c=connection {
            c.send(content:frame,completion:.contentProcessed{[weak c] error in if error != nil {c?.cancel()}})
        }
        if let bleNonce,ble?.ready==true {
            ble?.sendStatus(nonce:bleNonce,status:status)
        }
    }
    private func handleIncomingProject(_ payload:Data, bleNonce:Data?=nil) {
        guard self.pending == nil, let n = self.projects.receive(payload) else { return }
        self.projectBLENonce = bleNonce
        self.shownCode = n.token
        self.last=n.text.project+" · "+n.text.summary+" · "+n.code.prefix(6)
        self.projectStatus(n,80)
        self.projectForward?(n)
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(max(0,n.expires-Int(Date().timeIntervalSince1970)))){[weak self] in
            guard let self,self.shownCode==n.token else{return}
            self.projects.finish(n.token)
            self.projectBLENonce=nil
            self.last="";self.shownCode=nil
        }
    }
    private func receiveProject(_ c:NWConnection,_ header:Data) {
        c.receive(minimumIncompleteLength:264,maximumLength:264){[weak self,weak c] bytes,_,done,error in
            DispatchQueue.main.async{
                guard let self,let c,c===self.connection else{return}
                guard !done,error==nil,let bytes,bytes.count==264 else{self.lost();return}
                self.handleIncomingProject(header + bytes, bleNonce: nil)
                self.receive(c)
            }
        }
    }
    private(set) var onceReady=false
    var garminReady=false {didSet {
        if !garminReady {
            if let project { projects.finish(project.token) }
            onceReady=false
        }
        if oldValue != garminReady {reportGarmin()}
    }}
    func setOnceReady(_ value:Bool) {
        guard garminReady, onceReady != value else{return}
        onceReady=value;reportGarmin()
    }
    // Reserved zero ID cannot match a live decision.
    private var garminStateByte: UInt8 { garminReady ? (onceReady ? 84 : 71) : 76 }
    private func reportGarmin(){
        let byte=garminStateByte
        if greeted,let c=connection {
            c.send(content:Data((Request.empty+(garminReady ? (onceReady ? "T":"G"):"L")).utf8),completion:.contentProcessed{[weak c] error in if error != nil{c?.cancel()}})
        }
        if ble?.ready==true {
            ble?.sendReady(byte)
        }
    }
    private var ble: BLECentral?
    private var bleSecret: Data?
    @Published private(set) var bleConnected = false
    private func ensureBLE(_ secret: Data) {
        if bleSecret == secret, ble != nil { return }
        stopBLE()
        guard let wire = BLEWire(secret: secret) else { return }
        let central = BLECentral(wire: wire)
        central.onConnectionChanged = { [weak self] connected in
            DispatchQueue.main.async {
                guard let self else { return }
                self.bleConnected = connected
                if connected {
                    self.ble?.sendReady(self.garminStateByte)
                    if !self.greeted { self.status = "Mac bağlı (BLE) · R53 Doti" }
                } else if !self.greeted {
                    self.status = self.paused ? "Mac bağlantısı duraklatıldı" : "Kayıtlı Mac aranıyor…"
                }
            }
        }
        central.onProjectFrame = { [weak self] payload, nonce in
            DispatchQueue.main.async {
                self?.handleIncomingProject(payload, bleNonce: nonce)
            }
        }
        bleSecret = secret
        ble = central
        central.start()
    }
    private func stopBLE() {
        ble?.stop()
        ble = nil
        bleSecret = nil
        bleConnected = false
    }
    private var inbox = Inbox()
    @Published var status = "Mac bağlantısı kapalı"
    @Published var scanning = false
    @Published var active = false
    @Published var last = ""
    private var connection: NWConnection?
    private var greeted = false
    private var shownCode: String?

    func scan() async {
        guard DataScannerViewController.isSupported,
              await AVCaptureDevice.requestAccess(for: .video),
              DataScannerViewController.isAvailable else {
            status = "Kamera kullanılamıyor. Ayarlar’dan kamera iznini kontrol et."
            return
        }
        scanning = true
    }

    @Published private(set) var remembered=false
    private var paused=false
    private var generation=UUID()
    private var nextDiscovery=false
    private var waitingCount=0
    private var candidate:LocalLink?
    func resume(){
        guard !paused,!scanning else{return}
        if connection != nil {
            // If returning from lock/background with an un-greeted stalled connection,
            // restart cleanly instead of leaving the UI stuck.
            guard !greeted else { return }
        }
        do {
            guard let link=try LocalLink.load() else {remembered=false;return}
            remembered=true
            ensureBLE(link.secret)
            dial(link,discover:nextDiscovery)
            nextDiscovery.toggle()
        } catch {status="Anahtar Zinciri için telefonun kilidini aç."}
    }
    func reconnect(){paused=false;resume()}
    func forget(){
        stop()
        if LocalLink.forget(){remembered=false;status="Mac eşleşmesi silindi"}
        else {status="Eşleşme silinemedi"}
    }
    func stop(_ message:String="Mac bağlantısı duraklatıldı"){
        paused=true
        waitingCount=0
        stopBLE()
        reset(message)
    }
    private func lost(){
        reset(bleConnected ? "Mac bağlı (BLE) · R53 Doti" : "Mac bağlantısı kesildi")
        guard remembered,!paused else{return}
        if !bleConnected { status="Kayıtlı Mac aranıyor…" }
        let id=generation
        DispatchQueue.main.asyncAfter(deadline:.now()+2){[weak self] in
            guard let self,self.generation==id else{return}
            self.resume()
        }
    }
    private func reset(_ message:String){
        if let project, projectBLENonce == nil { projects.finish(project.token) }
        generation=UUID()
        candidate=nil
        pending=nil
        let previous = connection
        connection = nil
        previous?.cancel()
        active = bleConnected
        greeted = false
        status = message
        if projectBLENonce == nil {
            last = ""
            shownCode = nil
        }
    }

    func pair(_ code: String) {
        guard scanning else { return }
        scanning = false
        guard let link = LocalLink(code) else { stop("Geçersiz yerel kod. Mac’teki kodu tara."); return }
        paused=false
        dial(link,discover:false)
    }
    private func dial(_ link:LocalLink,discover:Bool){
        reset(remembered ? "Kayıtlı Mac aranıyor…" : "Mac’e bağlanılıyor…")
        candidate=link
        let c = discover ? NWConnection(to:.service(name:link.serviceName,type:LocalLink.serviceType,domain:"local.",interface:nil),using:link.parameters()) : link.connect()
        connection = c
        active = true
        c.stateUpdateHandler = { [weak self, weak c] state in
            DispatchQueue.main.async {
                guard let self, let c, self.connection === c else { return }
                switch state {
                case .ready:
                    guard LocalLink.paired(c) else { self.stop("Eşleştirme doğrulanamadı."); return }
                    self.waitingCount=0
                    self.receive(c)
                case .waiting where self.greeted: self.lost()
                case .waiting:
                    self.waitingCount+=1
                    if self.waitingCount>=2 {
                        self.status = "Aynı Wi-Fi ağını ve yerel ağ iznini kontrol et."
                    } else {
                        self.status = self.remembered ? "Kayıtlı Mac aranıyor…" : "Mac’e bağlanılıyor…"
                    }
                case .failed, .cancelled: self.lost()
                default: break
                }
            }
        }
        c.start(queue:.main)
        DispatchQueue.main.asyncAfter(deadline:.now()+(remembered ? 5:20)) { [weak self, weak c] in
            guard let self, let c, self.connection === c, !self.greeted else { return }
            self.lost()
        }
    }

    private func receive(_ c: NWConnection) {
        let count = greeted ? 57 : 1
        c.receive(minimumIncompleteLength:count, maximumLength:count) { [weak self,weak c] data,_,done,error in
            DispatchQueue.main.async {
                guard let self, let c, self.connection === c else { return }
                guard !done, error == nil, let bytes=data, bytes.count == count else {
                    self.lost(); return
                }
                if !self.greeted && LocalLink.acceptsHello(bytes) {
                    if !self.remembered {
                        guard let link=self.candidate,link.remember() else {
                            self.stop("Kayıt başarısız. Mac eşleşmesini unut ve yeniden tara.");return
                        }
                        self.remembered=true
                        self.ensureBLE(link.secret)
                    } else if let link=self.candidate {
                        self.ensureBLE(link.secret)
                    }
                    self.nextDiscovery=false
                    self.waitingCount=0
                    self.greeted = true
                    self.reportGarmin()
                    self.status = "Mac bağlı · R53 Doti"
                } else if self.greeted, bytes.dropFirst(22).prefix(3)==Data("P20".utf8) {
                    self.receiveProject(c,bytes);return
                } else if self.greeted, let request=Request(bytes,&self.inbox) {
                    let ticket=request.ticket
                    if request.live {self.pending=request}
                    self.last = "İzin isteği algılandı · " + ticket.code + "\n" + ticket.categoryLabel + "\nÇalışma bağlamı: " + ticket.scopeLabel + "\n" + ticket.actionLabel + (request.live ? "\nKarar saatte · 25 saniye" : "\nKarar Mac’te.")
                    self.shownCode = ticket.code
                    let delay = max(0, ticket.expires - Int(Date().timeIntervalSince1970))
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(delay)) { [weak self] in
                        guard let self, self.shownCode == ticket.code else { return }
                        if self.pending?.token==request.token { self.pending=nil }
                        self.shownCode = nil
                        self.last = ""
                    }
                    self.forward?(request)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    self.stop(self.greeted ? "Geçersiz, tekrarlı veya süresi dolmuş kod." : "Mac/telefon sürümü eşleşmiyor. Mac ve telefon aynı uyumlu kapsamda olmalı."); return
                }
                self.receive(c)
            }
        }
    }
}

struct NoticePanel: View {
    @State private var confirmForget = false
    @ObservedObject var model: Notices
    @Environment(\.scenePhase) private var phase

    private var connected: Bool { model.status.contains("Mac bağlı") }
    private var mint: Color { Color(red: 0.341, green: 0.949, blue: 0.804) }
    private var ice: Color { Color(red: 0.663, green: 0.737, blue: 1.0) }
    private var coral: Color { Color(red: 1.0, green: 0.573, blue: 0.537) }
    private var card: Color { Color(red: 0.063, green: 0.090, blue: 0.141) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("MAC · CODEX / ANTIGRAVITY", systemImage: "desktopcomputer")
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(ice)
                Spacer()
                Circle()
                    .fill(connected ? mint : (model.active ? Color(red: 0.976, green: 0.796, blue: 0.463) : .gray))
                    .frame(width: 8, height: 8)
            }

            Text(model.status)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            if !model.last.isEmpty {
                Text(model.last)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(mint)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(mint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityAddTraits(.isStaticText)
            }

            Text("Yeni istekler için arka planda veya ekranda açık kalır.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.50))

            if model.active {
                Button { model.stop() } label: {
                    Text("Bağlantıyı kapat")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ice)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                }
            } else if model.remembered {
                Button { model.reconnect() } label: {
                    Text("Yeniden bağlan")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(mint, in: RoundedRectangle(cornerRadius: 16))
                }
            } else {
                Button { Task { await model.scan() } } label: {
                    Label("Mac’teki QR kodunu tara", systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(mint, in: RoundedRectangle(cornerRadius: 16))
                }
            }

            if model.remembered {
                Button(role: .destructive) { confirmForget = true } label: {
                    Text("Eşleşmeyi unut")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(coral.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }
                .confirmationDialog("Yeni QR gerekecek.", isPresented: $confirmForget) {
                    Button("Mac eşleşmesini sil", role: .destructive) { model.forget() }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .sheet(isPresented: $model.scanning) {
            NavigationStack {
                Reader(model: model)
                    .navigationTitle("Kendi Mac’ini tara")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Vazgeç") { model.scanning = false } }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            model.scanning = false
        }
        .onChange(of: phase) { _, new in
            if new == .background { model.scanning = false }
        }
    }
}

struct Reader: UIViewControllerRepresentable {
    let model: Notices
    func makeCoordinator() -> Coordinator { Coordinator(model) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes:[.barcode(symbologies:[.qr])],recognizesMultipleItems:false)
        scanner.delegate = context.coordinator
        DispatchQueue.main.async {
            do { try scanner.startScanning() }
            catch { model.scanning = false; model.stop("Kamera başlatılamadı.") }
        }
        return scanner
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }
    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let model: Notices
        init(_ model: Notices) { self.model = model }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems:[RecognizedItem], allItems:[RecognizedItem]) {
            for case .barcode(let item) in addedItems {
                guard let code = item.payloadStringValue, code.hasPrefix("R53v10|") else { continue }
                dataScanner.stopScanning()
                model.pair(code)
                break
            }
        }
    }
}
