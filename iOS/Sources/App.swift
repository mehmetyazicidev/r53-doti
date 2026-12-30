import SwiftUI
import UIKit
import UserNotifications

@MainActor final class BridgeModel: ObservableObject {
    let notices = Notices()
    private let transport = GarminBridge()
    private var foreground = false
    private let notifications = UNUserNotificationCenter.current()
    @Published private(set) var alertPermission: UNAuthorizationStatus?
    private var alertID: String?

    func refreshAlerts() async {
        alertPermission = await notifications.notificationSettings().authorizationStatus
    }

    func enableAlerts() async {
        do {
            _ = try await notifications.requestAuthorization(options: [.alert, .sound])
        } catch {
            delivery = "Bildirim izni alınamadı. iPhone ayarlarını kontrol et."
        }
        await refreshAlerts()
    }

    private func clearAlert() {
        guard let alertID else { return }
        self.alertID = nil
        notifications.removePendingNotificationRequests(withIdentifiers: [alertID])
        notifications.removeDeliveredNotifications(withIdentifiers: [alertID])
    }

    private func alertForProject() {
        clearAlert()
        if foreground {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        guard alertPermission == .authorized else { return }
        // A short, non-actionable cue for iOS notification mirroring. Only
        // the separate Garmin card carries the decision and its identity.
        let id = "doti-cue-" + UUID().uuidString
        alertID = id
        let content = UNMutableNotificationContent()
        content.title = "R53 Doti · İzin isteği"
        content.body = "Saatte R53 Doti kartını aç."
        content.sound = .default
        notifications.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if self.alertID != id {
                    self.notifications.removeDeliveredNotifications(withIdentifiers: [id])
                } else if error != nil {
                    self.clearAlert()
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.alertID == id { self?.clearAlert() }
        }
    }
    private var ready = false
    private var current = UUID()
    @Published var candidateName: String?
    @Published var status = "Saat seçilmedi"
    @Published var delivery = "R53 Doti uygulamasını saatte açıp kadrana dön."
    @Published private var trial: ReplyTrial?
    @Published var testStatus = "Saatte R53 Doti açıkken başlat. Test izin vermez."
    @Published var timing = ""
    private var wentToBackground = false
    private var returned = false
    func enteredBackground() {
        if trial != nil { wentToBackground = true }
    }
    func returning() {
        if trial != nil && wentToBackground { returned = true }
    }
    var canStart: Bool { ready && trial == nil && notices.pending == nil }
    private var now: Int { Int(Date().timeIntervalSince1970) }
    private func stopTrial(_ reason:String) {
        guard let t = trial else { return }
        trial = nil
        testStatus = "Test \(t.id.prefix(6)) · " + reason
    }
    func startTrial() {
        guard foreground, canStart else { return }
        let t = ReplyTrial(started:now)
        timing = ""
        wentToBackground = false
        returned = false
        trial = t
        testStatus = "Test \(t.id.prefix(6)) · Saatten yanıt bekleniyor (60 sn)"
        transport.sendPacket(t.packet) { [weak self] ok in
            MainActor.assumeIsolated {
                guard let self, self.trial?.id == t.id, !ok else { return }
                self.stopTrial("Aktarım başarısız")
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+60) { [weak self] in
            guard let self, self.trial?.id == t.id else { return }
            self.stopTrial("Süre doldu")
        }
    }
    // Wake the Garmin service only for this pending request. No command or choice.
    private func checkCard(_ request:Request, attempt:Int=0) {
        guard attempt<5, request.valid(), request.ticket.expires-now>4 else {return}
        DispatchQueue.main.asyncAfter(deadline:.now()+4) { [weak self] in
            guard let self,self.ready,self.notices.pending?.token==request.token,
                  request.valid(),self.trial==nil else{return}
            self.transport.sendPacket(["v":14,"kind":"check","id":request.token,
                "expires":request.ticket.expires]) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self,self.notices.pending?.token==request.token else{return}
                        self.checkCard(request,attempt:attempt+1)
                    }
                }
        }
    }
    private func offer(_ request:Request, initial:Bool=true) {
        guard request.live,request.valid(),notices.pending?.token==request.token else {return}
        guard ready,trial==nil else {notices.complete(request);delivery="İsteği Mac’te incele.";return}
        if initial {checkCard(request)}
        let t=request.ticket
        delivery="Saatten karar bekleniyor · "+t.code
        transport.sendPacket(["v":14,"kind":"permission","id":request.token,"code":t.code,"expires":t.expires,"action":t.action]) { [weak self] ok in
            MainActor.assumeIsolated {
                guard let self,!ok,self.notices.pending?.token==request.token else{return}
                self.notices.complete(request)
                self.delivery="Saate iletilemedi. Mac’i kontrol et."
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(max(0,t.expires-now))) { [weak self] in
            guard let self,self.delivery=="Saatten karar bekleniyor · "+t.code else{return}
            self.delivery="İstek zaman aşımına uğradı."
        }
    }
    private var probe:OnceProbe?
    @Published var canRefresh=false
    func refreshWatch(){
        guard notices.pending==nil, notices.project==nil,trial==nil else{return}
        transport.refreshStatus()
    }
    private var probeResult=""
    private func verifyOnce(retry:Bool=false) {
        guard ready,probe==nil,notices.pending==nil,notices.project==nil,trial==nil else{return}
        let check=OnceProbe(retry:retry)
        probe=check
        notices.setOnceReady(false)
        probeResult="Garmin aktarımı tamamlanmadı"
        delivery=retry ? "Tek onay bağlantısı yeniden kontrol ediliyor…" : "Tek onay desteği kontrol ediliyor…"
        transport.sendProbe(check.packet){[weak self] error in
            MainActor.assumeIsolated {
                guard let self,self.probe?.id==check.id else{return}
                self.probeResult=error ?? "Garmin aktarımı tamamlandı, saatten geçerli yanıt gelmedi"
                self.delivery=error ?? "Garmin’e iletildi · Saat yanıtı bekleniyor"
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(check.lifetime)){[weak self] in
            guard let self,self.probe?.id==check.id else{return}
            self.probe=nil
            guard self.ready,self.notices.pending==nil,self.notices.project==nil,self.trial==nil else{return}
            if !retry {self.verifyOnce(retry:true);return}
            self.delivery=self.probeResult+". Saatte R53 Doti’i açıp tekrar kontrol et."
        }
    }
    private func checkProject(_ n:ProjectNotice) {
        DispatchQueue.main.asyncAfter(deadline:.now()+4){[weak self] in
            guard let self,self.ready,n.valid,self.notices.project?.token==n.token else{return}
            self.transport.sendPacket(["v":20,"kind":"projectCheck","code":n.code,"id":n.token,"expires":n.expires]){_ in}
            self.checkProject(n)
        }
    }
    init() {
        canRefresh = transport.hasSavedDevice
        notices.projectForward={ [weak self] n in
            guard let self else{return}
            guard self.ready,self.notices.onceReady,self.trial==nil else{self.notices.projectStatus(n,70);return}
            self.alertForProject()
            self.delivery="Tek onay · Saat kararı bekleniyor"
            self.checkProject(n)
            self.transport.sendPacket(n.packet){[weak self] ok in
                MainActor.assumeIsolated {
                    guard let self,self.notices.project?.token==n.token else{return}
                    if !ok { self.clearAlert() }
                    self.notices.projectStatus(n,ok ? 83:70)
                    self.delivery=ok ? "Garmin’e gönderildi":"Aktarım başarısız · Saat onayı alınamadı"
                }
            }
        }
        transport.onMessage = { [weak self] packet in
            MainActor.assumeIsolated {
                guard let self,self.ready,let payload=packet as? [String:Any] else{return}
                if let check=self.probe,check.matches(payload) {
                    self.probe=nil
                    self.notices.setOnceReady(true)
                    self.delivery="Tek onay · Saat hazır"
                    return
                }
                if payload["kind"] as? String=="onceReady" {
                    if self.probe != nil {self.probeResult="Saat yanıtı güncel sorguyla eşleşmedi"}
                    return
                }
                if payload.count==2,payload["kind"] as? String=="ready",payload["v"] as? Int==14,
                   self.notices.pending==nil,!self.notices.onceReady {
                    self.verifyOnce()
                    return
                }
                if let n=self.notices.project,let b=n.answer(payload) {
                    // Keep the short iOS cue alive on watch receipt (seen=87) so ANCS can mirror it;
                    // clear immediately on final decision (allowOnce=65 / deny=78), send error, new request, or 4s timer.
                    if b != 87 { self.clearAlert() }
                    self.notices.projectStatus(n,b)
                    self.delivery=b==78 ? "Ret kararı gönderildi":(b==87 ? "Saat aldı":"Tek seferlik onay gönderildi")
                    return
                }
                if let req=self.notices.pending {
                    if payload.count==2,payload["v"] as? Int==14,payload["kind"] as? String=="ready" {
                        self.offer(req,initial:false)
                    } else if let reply=req.reply(payload) {
                        self.notices.complete(req,reply)
                        self.delivery=(reply.last==89 ? "Onay":"Ret")+" alındı · Sonucu Mac’te kontrol et."
                    }
                    return
                }
                guard let t = self.trial,
                      let p = packet as? [String:Any],
                      let choice = t.result(p, now:self.now) else { return }
                let state = UIApplication.shared.applicationState
                let mode = state == .active ? "ön plan" : (state == .background ? "arka plan" : "pasif")
                let elapsed = max(0,self.now - t.started)
                let phase = t.phase(background:self.wentToBackground, returned:self.returned, active:state == .active)
                self.timing = "Yanıt " + String(elapsed) + ". saniyede işlendi. " + phase
                self.stopTrial(choice + " alındı · " + mode)
            }
        }
        transport.onStatus = { [weak self] ready, detail in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.ready = ready
                self.notices.garminReady=ready
                if ready {self.verifyOnce()} else {self.probe=nil}
                self.status = detail
                self.candidateName = self.transport.candidateName
                self.canRefresh = self.transport.hasSavedDevice && self.candidateName == nil
                if !ready { if let r=self.notices.pending {self.notices.complete(r)}; self.stopTrial("Bağlantı kesildi"); self.current = UUID(); self.delivery = "Saat bağlantısı bekleniyor." }
            }
        }
        notices.forward = { [weak self] request in
            guard let self, self.notices.onceReady else { return }
            if request.live {self.offer(request);return}
            let ticket=request.ticket
            let id = UUID()
            self.current = id
            guard self.foreground, self.ready, ticket.expires > Int(Date().timeIntervalSince1970) else {
                self.delivery = "Yalnız telefonda görüldü."
                return
            }
            self.delivery = "Gönderiliyor…"
            self.transport.sendPacket(["v":12, "kind":"detail", "code":ticket.code,"expires":ticket.expires,"category":ticket.category,"action":ticket.action,"scope":ticket.scope]) { [weak self] ok in
                MainActor.assumeIsolated {
                    guard let self, self.current == id else { return }
                    self.delivery = ok ? "Garmin’e iletildi. Kodu saatte kontrol et." : "Saat aktarımı başarısız."
                }
            }
        }
        transport.initializeSDK()
    }
    func selection(_ url: URL, source: String?) -> Bool { transport.handleSelectionURL(url, source:source) }
    func confirm(_ accept: Bool) { canRefresh=accept;transport.confirmCandidate(accept) }
    func pair() { canRefresh=false; if let r=notices.pending {notices.complete(r)}; stopTrial("Seçim değişti"); transport.selectDevice() }
    func foregroundChanged(_ active: Bool) {
        foreground = active
        if active, let t = trial, !t.valid(now) { stopTrial("Süre doldu") }
        if active {
            Task { await refreshAlerts() }
            transport.checkSelectionReturn()
            if !ready && transport.hasSavedDevice && candidateName == nil {
                transport.refreshStatus()
            }
            notices.resume()
        } else { current = UUID() }
    }
}

private struct DotiPalette {
    static let bg = Color(red: 0.024, green: 0.039, blue: 0.067)
    static let card = Color(red: 0.063, green: 0.090, blue: 0.141)
    static let border = Color.white.opacity(0.08)
    static let mint = Color(red: 0.341, green: 0.949, blue: 0.804)
    static let ice = Color(red: 0.663, green: 0.737, blue: 1.0)
    static let amber = Color(red: 0.976, green: 0.796, blue: 0.463)
    static let coral = Color(red: 1.0, green: 0.573, blue: 0.537)
}

private struct DotiMascotBadge: View {
    let dotColor: Color
    @State private var floatUp = false
    @State private var blinking = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                Circle()
                    .fill(dotColor.opacity(0.14))
                    .frame(width: 62, height: 62)
                // Minimal soft cloud silhouette matching the watch mascot
                ZStack {
                    Capsule().fill(Color(red: 0.94, green: 0.96, blue: 1.0))
                        .frame(width: 38, height: 24)
                        .offset(y: 4)
                    Circle().fill(Color(red: 0.95, green: 0.97, blue: 1.0))
                        .frame(width: 24, height: 24)
                        .offset(x: -5, y: -4)
                    Circle().fill(Color(red: 0.97, green: 0.98, blue: 1.0))
                        .frame(width: 22, height: 22)
                        .offset(x: 7, y: -2)
                    HStack(spacing: 6) {
                        Capsule()
                            .fill(Color(red: 0.13, green: 0.14, blue: 0.20))
                            .frame(width: 4.5, height: blinking ? 1.5 : 7)
                        Capsule()
                            .fill(Color(red: 0.13, green: 0.14, blue: 0.20))
                            .frame(width: 4.5, height: blinking ? 1.5 : 7)
                    }
                    .offset(y: 2)
                }
                .offset(y: floatUp ? -2.5 : 2.0)
            }
            Circle()
                .fill(DotiPalette.bg)
                .frame(width: 16, height: 16)
                .overlay(Circle().fill(dotColor).frame(width: 10, height: 10))
                .offset(x: -2, y: 2)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                floatUp = true
            }
            Timer.scheduledTimer(withTimeInterval: 3.8, repeats: true) { _ in
                withAnimation(.easeInOut(duration: 0.08)) { blinking = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    withAnimation(.easeInOut(duration: 0.08)) { blinking = false }
                }
            }
        }
    }
}

private struct StatusPill: View {
    let title: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.13), in: Capsule())
    }
}

struct BridgeScreen: View {
    @ObservedObject var model: BridgeModel
    @ObservedObject var notices: Notices

    private var watchReady: Bool {
        notices.onceReady || model.delivery.contains("hazır") || model.delivery == "Saat aldı"
    }
    private var macConnected: Bool {
        notices.status.contains("Mac bağlı") || notices.bleConnected
    }
    private var heroColor: Color {
        if macConnected && watchReady { return DotiPalette.mint }
        if macConnected || notices.active { return DotiPalette.amber }
        return DotiPalette.ice
    }
    private var versionLabel: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "32"
        return "v\(short) · \(build)"
    }
    private var cleanWatchName: String {
        if let range = model.status.range(of: " · Garmin") {
            return String(model.status[..<range.lowerBound])
        }
        return model.status
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.055, green: 0.095, blue: 0.165), DotiPalette.bg],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Header with animated Doti mascot badge
                    HStack(alignment: .center, spacing: 14) {
                        DotiMascotBadge(dotColor: heroColor)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text("R53 Doti")
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(versionLabel)
                                    .font(.caption2.monospaced().weight(.semibold))
                                    .foregroundStyle(DotiPalette.ice)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                            }
                            Text("Seçili salt okunur komutlara saatten tek onay.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.68))
                        }
                    }
                    .padding(.top, 8)

                    // Compact live chain status bar
                    HStack(spacing: 8) {
                        StatusPill(title: "Mac", color: macConnected ? DotiPalette.mint : (notices.active ? DotiPalette.amber : .gray))
                        StatusPill(title: "iPhone", color: DotiPalette.mint)
                        StatusPill(title: "Saat", color: watchReady ? DotiPalette.mint : DotiPalette.amber)
                        Spacer()
                        if model.alertPermission == .authorized {
                            Image(systemName: "bell.badge.fill")
                                .font(.caption)
                                .foregroundStyle(DotiPalette.mint)
                                .accessibilityLabel("Bildirim sesi açık")
                        }
                    }

                    // Watch card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Label("GARMIN SAAT", systemImage: "applewatch.radiowaves.left.and.right")
                                .font(.caption.monospaced().weight(.semibold))
                                .foregroundStyle(DotiPalette.ice)
                            Spacer()
                            if model.canRefresh {
                                Button(action: model.refreshWatch) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(DotiPalette.ice)
                                        .padding(7)
                                        .background(Color.white.opacity(0.07), in: Circle())
                                }
                                .accessibilityLabel("Saat durumunu yenile")
                            }
                        }

                        Text(cleanWatchName)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)

                        HStack(spacing: 8) {
                            Image(systemName: watchReady ? "checkmark.circle.fill" : "clock.fill")
                                .font(.subheadline)
                                .foregroundStyle(watchReady ? DotiPalette.mint : DotiPalette.amber)
                            Text(model.delivery)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(watchReady ? DotiPalette.mint : .white.opacity(0.85))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((watchReady ? DotiPalette.mint : DotiPalette.amber).opacity(0.10), in: RoundedRectangle(cornerRadius: 14))

                        if model.alertPermission == .notDetermined {
                            VStack(alignment: .leading, spacing: 8) {
                                Button {
                                    Task { await model.enableAlerts() }
                                } label: {
                                    Label("Sesli bildirimleri aç", systemImage: "bell.badge")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DotiPalette.mint)
                                .foregroundStyle(.black)
                                Text("Kısa uyarı iPhone’dan Garmin’e yansıtılabilir. Kararı saat kartında verirsin.")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                        } else if model.alertPermission == .denied {
                            Button {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("Bildirim ayarlarını aç", systemImage: "bell.slash")
                                    .font(.subheadline.weight(.medium))
                            }
                            .tint(DotiPalette.amber)
                        }

                        if let name = model.candidateName {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(verbatim: name)
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                HStack(spacing: 10) {
                                    Button("Vazgeç") { model.confirm(false) }
                                        .buttonStyle(.bordered)
                                        .frame(maxWidth: .infinity)
                                    Button("Bu benim saatim") { model.confirm(true) }
                                        .buttonStyle(.borderedProminent)
                                        .tint(DotiPalette.mint)
                                        .foregroundStyle(.black)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
                        }

                        Button(action: model.pair) {
                            HStack {
                                Image(systemName: "link.circle.fill")
                                Text("Garmin saatini seç")
                                    .fontWeight(.semibold)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .opacity(0.6)
                            }
                            .font(.subheadline)
                            .foregroundStyle(DotiPalette.mint)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(DotiPalette.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 16))
                        }

                        Text("Saatte R53 Doti’i açıp kadrana dön; uyarılar arka planda gelir.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.48))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DotiPalette.card, in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(DotiPalette.border, lineWidth: 1))

                    // Mac / Codex / Antigravity card
                    NoticePanel(model: notices)

                    // Footer
                    HStack {
                        Image(systemName: "lock.shield")
                            .font(.caption2)
                        Text("26 salt okunur komut · Diğer izinler Mac’te kalır.")
                            .font(.caption2)
                    }
                    .foregroundStyle(.white.opacity(0.40))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
        .preferredColorScheme(.dark)
    }
}
@main @MainActor final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.identifier.hasPrefix("doti-cue-") ? [.list, .sound] : []
    }
    // Process-scoped Garmin SDK and state; no pre-scene UIWindow.
    lazy var model = BridgeModel()
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        _ = model
        return true
    }
}

@MainActor final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var model: BridgeModel? { (UIApplication.shared.delegate as? AppDelegate)?.model }
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene, let model else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: BridgeScreen(model: model, notices: model.notices))
        self.window = window
        window.makeKeyAndVisible()
        // A terminated process has no outstanding device-selector request; the existing
        // Garmin adapter rejects it fail-closed. Never accept an unauthenticated URL.
        handle(connectionOptions.urlContexts)
    }
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) { handle(URLContexts) }
    private func handle(_ contexts: Set<UIOpenURLContext>) {
        guard contexts.count == 1, let context = contexts.first else { return }
        _ = model?.selection(context.url, source: context.options.sourceApplication)
    }
    func sceneDidBecomeActive(_ scene: UIScene) { model?.foregroundChanged(true) }
    func sceneWillResignActive(_ scene: UIScene) { model?.foregroundChanged(false) }
    func sceneWillEnterForeground(_ scene: UIScene) { model?.returning() }
    func sceneDidEnterBackground(_ scene: UIScene) { model?.enteredBackground(); model?.foregroundChanged(false) }
    func sceneDidDisconnect(_ scene: UIScene) { model?.foregroundChanged(false); window = nil }
}
