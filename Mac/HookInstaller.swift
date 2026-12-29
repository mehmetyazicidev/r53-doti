import Foundation
import CryptoKit

struct HookInstallState {
    var bundledAvailable: Bool = false
    var codexConnected: Bool = false
    var agyConnected: Bool = false
    var codexDetail: String = "Kontrol ediliyor…"
    var agyDetail: String = "Kontrol ediliyor…"
}

enum HookInstallerError: LocalizedError {
    case missingBundle
    case invalidJSON
    var errorDescription: String? {
        switch self {
        case .missingBundle:
            return "Uygulama paketinde gömülü kanca dosyaları bulunamadı."
        case .invalidJSON:
            return "Mevcut ~/.gemini/config/hooks.json okunamadı."
        }
    }
}

enum HookInstaller {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let installRoot = home.appendingPathComponent(".local/share/r53-doti", isDirectory: true)
    static let installedCatalog = installRoot.appendingPathComponent("Catalog", isDirectory: true)
    static let installedAgyHook = installRoot.appendingPathComponent("r53-doti-agy-hook")
    static let installedCodexNotice = installedCatalog.appendingPathComponent("plugins/r53-esle/hooks/r53-notice")
    static let codexConfigURL = home.appendingPathComponent(".codex/config.toml")
    static let codexCacheRoot = home.appendingPathComponent(".codex/plugins/cache/r53-local/r53-esle", isDirectory: true)
    static let agyHooksURL = home.appendingPathComponent(".gemini/config/hooks.json")

    static var bundledHooksRoot: URL? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("Hooks", isDirectory: true),
              FileManager.default.fileExists(atPath: url.appendingPathComponent("r53-doti-agy-hook").path),
              FileManager.default.fileExists(atPath: url.appendingPathComponent("Catalog/plugins/r53-esle/hooks/r53-notice").path) else {
            return nil
        }
        return url
    }

    static func sha256(of url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func backupIfExists(_ url: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backup = url.appendingPathExtension("bak-\(stamp)")
        try? fm.copyItem(at: url, to: backup)
    }

    private static func makeExecutable(_ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    static func status() -> HookInstallState {
        var state = HookInstallState()
        guard let bundled = bundledHooksRoot else {
            state.bundledAvailable = false
            state.codexDetail = "Bu derlemede gömülü kanca paketi yok."
            state.agyDetail = "Bu derlemede gömülü kanca paketi yok."
            return state
        }
        state.bundledAvailable = true

        let bundledNoticeHash = sha256(of: bundled.appendingPathComponent("Catalog/plugins/r53-esle/hooks/r53-notice"))
        let installedNoticeHash = sha256(of: installedCodexNotice)
        let codexConfig = (try? String(contentsOf: codexConfigURL, encoding: .utf8)) ?? ""
        let codexPathOK = codexConfig.contains("source = \"\(installedCatalog.path)\"")
        let codexEnabled = codexConfig.contains("[plugins.\"r53-esle@r53-local\"]") && codexConfig.contains("enabled = true")
        if codexPathOK && codexEnabled && bundledNoticeHash != nil && bundledNoticeHash == installedNoticeHash {
            state.codexConnected = true
            state.codexDetail = "Bağlı · güncel sürüm kurulu"
        } else if codexPathOK {
            state.codexDetail = "Güncelleme hazır · tekrar bağla"
        } else {
            state.codexDetail = "Henüz bağlanmadı"
        }

        let bundledAgyHash = sha256(of: bundled.appendingPathComponent("r53-doti-agy-hook"))
        let installedAgyHash = sha256(of: installedAgyHook)
        let agyConfig = (try? String(contentsOf: agyHooksURL, encoding: .utf8)) ?? ""
        let agyPathOK = agyConfig.contains(installedAgyHook.path) || agyConfig.contains(installedAgyHook.path.replacingOccurrences(of: "/", with: "\\/"))
        if agyPathOK && bundledAgyHash != nil && bundledAgyHash == installedAgyHash {
            state.agyConnected = true
            state.agyDetail = "Bağlı · güncel sürüm kurulu"
        } else if agyPathOK {
            state.agyDetail = "Güncelleme hazır · tekrar bağla"
        } else {
            state.agyDetail = "Henüz bağlanmadı"
        }
        return state
    }

    static func installCodex() throws -> String {
        guard let bundled = bundledHooksRoot else { throw HookInstallerError.missingBundle }
        let fm = FileManager.default
        let srcCatalog = bundled.appendingPathComponent("Catalog", isDirectory: true)
        try fm.createDirectory(at: installRoot, withIntermediateDirectories: true)
        if fm.fileExists(atPath: installedCatalog.path) {
            try fm.removeItem(at: installedCatalog)
        }
        try fm.copyItem(at: srcCatalog, to: installedCatalog)
        try makeExecutable(installedCodexNotice)

        // Update ~/.codex/config.toml preserving all unrelated settings.
        let codexDir = codexConfigURL.deletingLastPathComponent()
        try fm.createDirectory(at: codexDir, withIntermediateDirectories: true)
        backupIfExists(codexConfigURL)
        var text = (try? String(contentsOf: codexConfigURL, encoding: .utf8)) ?? ""
        text = upsertTOMLSection(
            text,
            header: "[marketplaces.r53-local]",
            body: "source_type = \"local\"\nsource = \"\(installedCatalog.path)\""
        )
        text = upsertTOMLSection(
            text,
            header: "[plugins.\"r53-esle@r53-local\"]",
            body: "enabled = true"
        )
        try text.write(to: codexConfigURL, atomically: true, encoding: .utf8)

        // Replace Codex plugin cache with the exact bundled version so Codex never shows an empty list.
        if fm.fileExists(atPath: codexCacheRoot.path) {
            try? fm.removeItem(at: codexCacheRoot)
        }
        let pluginJSON = srcCatalog.appendingPathComponent("plugins/r53-esle/.codex-plugin/plugin.json")
        if let data = try? Data(contentsOf: pluginJSON),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let version = obj["version"] as? String, !version.isEmpty {
            let cacheDst = codexCacheRoot.appendingPathComponent(version, isDirectory: true)
            try fm.createDirectory(at: codexCacheRoot, withIntermediateDirectories: true)
            try fm.copyItem(at: srcCatalog.appendingPathComponent("plugins/r53-esle", isDirectory: true), to: cacheDst)
            try makeExecutable(cacheDst.appendingPathComponent("hooks/r53-notice"))
        }
        return "Codex bağlandı. Codex’te gerekirse kancaya bir kez güven verip kullanabilirsin."
    }

    static func installAntigravity() throws -> String {
        guard let bundled = bundledHooksRoot else { throw HookInstallerError.missingBundle }
        let fm = FileManager.default
        let srcHook = bundled.appendingPathComponent("r53-doti-agy-hook")
        try fm.createDirectory(at: installRoot, withIntermediateDirectories: true)
        if fm.fileExists(atPath: installedAgyHook.path) {
            try fm.removeItem(at: installedAgyHook)
        }
        try fm.copyItem(at: srcHook, to: installedAgyHook)
        try makeExecutable(installedAgyHook)

        let dir = agyHooksURL.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        backupIfExists(agyHooksURL)

        var root: [String: Any] = [:]
        if fm.fileExists(atPath: agyHooksURL.path) {
            let data = try Data(contentsOf: agyHooksURL)
            if !data.isEmpty {
                guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw HookInstallerError.invalidJSON
                }
                root = parsed
            }
        }
        root["r53-doti"] = [
            "PreToolUse": [
                [
                    "matcher": "run_command",
                    "hooks": [
                        [
                            "type": "command",
                            "command": installedAgyHook.path,
                            "timeout": 30
                        ]
                    ]
                ]
            ]
        ]
        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try out.write(to: agyHooksURL, options: .atomic)
        return "Antigravity bağlandı. Yeni bir sohbet açtığında etkin olur."
    }

    private static func upsertTOMLSection(_ original: String, header: String, body: String) -> String {
        var lines = original.components(separatedBy: .newlines)
        let block = [header] + body.components(separatedBy: .newlines)
        if let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == header }) {
            var end = start + 1
            while end < lines.count {
                let trimmed = lines[end].trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") { break }
                end += 1
            }
            lines.replaceSubrange(start..<end, with: block + [""])
            return lines.joined(separator: "\n")
        }
        var result = original
        if !result.isEmpty && !result.hasSuffix("\n") { result += "\n" }
        if !result.isEmpty { result += "\n" }
        result += block.joined(separator: "\n") + "\n"
        return result
    }
}
