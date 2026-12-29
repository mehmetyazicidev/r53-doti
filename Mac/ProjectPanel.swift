import AppKit

final class ProjectPanel: NSObject {
    private let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:580,height:434),
                                 styleMask:[.titled,.closable], backing:.buffered, defer:false)
    private let store = ProjectStore()
    private let status = NSTextField(wrappingLabelWithString:"")
    private let rows = NSStackView()
    private var projects = [Project]()
    var changed: (Int) -> Void = { _ in }

    override init() {
        super.init()
        panel.title = "R53 Doti · Proje bildirimleri"
        panel.isReleasedWhenClosed = false
        panel.center()
        let intro = NSTextField(wrappingLabelWithString:"Yalnız seçtiğin klasördeki izin istekleri bildirim üretir. Proje adı ve kısa iş açıklaması telefonda ve saat bildiriminde görünür.")
        intro.frame = NSRect(x:20,y:365,width:540,height:50)
        let scroll = NSScrollView(frame:NSRect(x:20,y:100,width:540,height:260))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 6
        rows.edgeInsets = NSEdgeInsets(top:8,left:8,bottom:8,right:8)
        scroll.documentView = rows
        status.frame = NSRect(x:20,y:12,width:365,height:76)
        let add = NSButton(title:"Klasör ekle…",target:self,action:#selector(pick))
        add.frame = NSRect(x:390,y:34,width:170,height:32)
        for view:NSView in [intro,scroll,status,add] { panel.contentView?.addSubview(view) }
    }

    @objc func show() { reload(); panel.makeKeyAndOrderFront(nil) }

    func reload() {
        for row in rows.arrangedSubviews { row.removeFromSuperview() }
        projects = []
        do {
            projects = try store.load()
            var active = 0
            for (i,item) in projects.enumerated() {
                let valid = (try? Project(URL(fileURLWithPath:item.path))) == item
                if valid { active += 1 }
                let label = NSTextField(labelWithString:(valid ? "" : "Pasif · ") + item.path)
                label.lineBreakMode = .byTruncatingMiddle
                label.toolTip = item.path
                label.widthAnchor.constraint(equalToConstant:407).isActive = true
                let remove = NSButton(title:"Kaldır",target:self,action:#selector(deleteRow(_:)))
                remove.tag = i
                rows.addArrangedSubview(NSStackView(views:[label,remove]))
            }
            rows.frame.size = rows.fittingSize
            status.stringValue = projects.isEmpty ? "Henüz klasör seçmedin." :
                "\(active) / \(projects.count) klasör uygun. Pasif klasörleri kontrol edip yeniden ekle."
            changed(active)
        } catch {
            status.stringValue = "Proje listesi güvenle okunamadı. Kayıtlar korunuyor."
            changed(0)
        }
    }

    @objc private func pick() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = true
        picker.prompt = "Bildirimlere ekle"
        picker.beginSheetModal(for:panel) { [self] result in
            guard result == .OK else { return }
            do {
                var list = try store.load()
                for url in picker.urls {
                    let project = try Project(url)
                    list.removeAll { $0.path == project.path }
                    list.append(project)
                }
                try store.save(list)
                reload()
            } catch ProjectError.conflict {
                status.stringValue = "Yerel Codex ayarı veya kancası bulunan bir klasör var. Seçim eklenmedi."
            } catch {
                status.stringValue = "Seçim kaydedilemedi. Klasör sahipliğini ve 64 proje sınırını kontrol et."
            }
        }
    }

    @objc private func deleteRow(_ sender:NSButton) {
        do {
            let project = projects[sender.tag]
            try store.save(try store.load().filter { $0 != project })
            reload()
        } catch { status.stringValue = "Klasör listeden kaldırılamadı." }
    }
}
