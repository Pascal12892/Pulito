import AppKit
import CoreServices
import Foundation
import Observation

// MARK: - Modelle

enum UpdateSourceKind: Sendable, Equatable {
    case appStore(adamID: String?)
    case sparkle(feed: URL)
    case electronGitHub(owner: String, repo: String)
    case electronGeneric(base: URL)
    case homebrew(cask: String)
    case selfUpdating(String)
    case unknown

    var label: String {
        switch self {
        case .appStore: "App Store"
        case .sparkle: "Update-Feed des Herstellers"
        case .electronGitHub: "GitHub-Releases"
        case .electronGeneric: "Update-Server des Herstellers"
        case .homebrew: "Homebrew"
        case .selfUpdating(let name): name
        case .unknown: "keine Quelle erkannt"
        }
    }
}

enum UpdateState: Sendable, Equatable {
    case available, current, notListed, selfManaged, unknown, failed(String)
}

struct AppUpdateItem: Identifiable, Sendable {
    var id: URL { url }
    let url: URL
    let name: String
    let bundleID: String
    let installed: String        // CFBundleShortVersionString
    let installedBuild: String   // CFBundleVersion
    var source: UpdateSourceKind
    var latest: String?
    var state: UpdateState = .unknown
    var storeURL: URL?           // App-Store-Seite
    var downloadURL: URL?        // Download oder Release-Seite
    var notes: String?
}

// MARK: - Versionen

enum VersionCompare {
    /// Vergleicht Versionsnummern wie Sparkle: Zahlenblöcke der Reihe nach.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func parts(_ v: String) -> [Int] {
        var s = v.trimmingCharacters(in: .whitespaces)
        if s.lowercased().hasPrefix("v") { s.removeFirst() }
        return s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
}

// MARK: - Sparkle-Feed lesen

private final class AppcastParser: NSObject, XMLParserDelegate {
    struct Entry { var version: String?; var short: String?; var minOS: String?; var channel: String?; var url: String?; var notes: String? }
    var entries: [Entry] = []
    private var current: Entry?
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = Entry() }
        if name == "enclosure", var c = current {
            c.url = attributes["url"] ?? c.url
            c.version = c.version ?? attributes["sparkle:version"]
            c.short = c.short ?? attributes["sparkle:shortVersionString"]
            current = c
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(data: block, encoding: .utf8) ?? "" }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:version": current?.version = t
        case "sparkle:shortVersionString": current?.short = t
        case "sparkle:minimumSystemVersion": current?.minOS = t
        case "sparkle:channel": current?.channel = t
        case "sparkle:releaseNotesLink": current?.notes = t
        case "item": if let c = current { entries.append(c) }; current = nil
        default: break
        }
    }
}

// MARK: - Updater

enum AppUpdater {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.httpAdditionalHeaders = ["User-Agent": "Pulito (macOS app updater)"]
        return URLSession(configuration: c)
    }()

    /// Alle installierten Apps mit ihrer Update-Quelle.
    static func discover() -> [AppUpdateItem] {
        let brew = homebrewCasks()
        var items: [AppUpdateItem] = []
        let dirs = [URL(fileURLWithPath: "/Applications"), FileUtils.home.appendingPathComponent("Applications")]
        var apps: [URL] = []
        for dir in dirs {
            for c in FileUtils.children(of: dir) {
                if c.pathExtension == "app" { apps.append(c) }
                else if (try? c.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    apps += FileUtils.children(of: c).filter { $0.pathExtension == "app" }
                }
            }
        }
        for app in apps {
            guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) as? [String: Any],
                  let id = info["CFBundleIdentifier"] as? String else { continue }
            let isMAS = FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/_MASReceipt/receipt").path)
            if id.hasPrefix("com.apple."), !isMAS { continue }
            let name = app.deletingPathExtension().lastPathComponent
            let short = info["CFBundleShortVersionString"] as? String ?? (info["CFBundleVersion"] as? String ?? "?")
            let build = info["CFBundleVersion"] as? String ?? short
            let source: UpdateSourceKind
            if isMAS {
                source = .appStore(adamID: spotlightAdamID(app))
            } else if let cask = brew[app.lastPathComponent] {
                source = .homebrew(cask: cask.token)
            } else if let feed = info["SUFeedURL"] as? String, let url = URL(string: feed) {
                source = .sparkle(feed: url)
            } else if let electron = electronFeed(app) {
                source = electron
            } else if id.hasPrefix("com.google.Chrome.app.") {
                source = .selfUpdating("Web-App – aktualisiert sich mit Chrome")
            } else if let own = selfUpdater(app, id: id) {
                source = .selfUpdating(own)
            } else if info["KSProductID"] != nil {
                source = .selfUpdating("aktualisiert sich selbst (Google Software Update)")
            } else if id.hasPrefix("com.microsoft.") {
                source = .selfUpdating("aktualisiert sich selbst (Microsoft AutoUpdate)")
            } else if id.hasPrefix("com.adobe.") {
                source = .selfUpdating("aktualisiert sich über Adobe Creative Cloud")
            } else {
                source = .unknown
            }
            var item = AppUpdateItem(url: app, name: name, bundleID: id, installed: short, installedBuild: build, source: source)
            if case .homebrew(let token) = source, let cask = brew[app.lastPathComponent] {
                item.latest = cask.version
                item.state = cask.outdated ? .available : .current
                item.downloadURL = URL(string: "https://formulae.brew.sh/cask/\(token)")
            }
            if case .selfUpdating = source { item.state = .selfManaged }
            items.append(item)
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Fragt alle Quellen ab (parallel).
    static func check(_ items: [AppUpdateItem]) async -> [AppUpdateItem] {
        var result = items
        // App Store: eine Sammelabfrage über die App-Store-Nummern
        let storeIDs = items.compactMap { item -> String? in
            if case .appStore(let id) = item.source { return id }
            return nil
        }
        let store = await appStoreLookup(storeIDs)
        for i in result.indices {
            guard case .appStore(let adam) = result[i].source else { continue }
            if let adam, let hit = store[adam] {
                result[i].latest = hit.version
                result[i].storeURL = URL(string: "macappstore://apps.apple.com/app/id\(adam)")
                result[i].state = VersionCompare.isNewer(hit.version, than: result[i].installed) ? .available : .current
                result[i].notes = hit.notes
            } else {
                result[i].state = .notListed
                result[i].storeURL = adam.flatMap { URL(string: "macappstore://apps.apple.com/app/id\($0)") }
            }
        }
        // Übrige Quellen parallel
        await withTaskGroup(of: (Int, AppUpdateItem).self) { group in
            for (i, item) in result.enumerated() {
                switch item.source {
                case .sparkle, .electronGitHub, .electronGeneric:
                    group.addTask { (i, await checkOne(item)) }
                default: break
                }
            }
            for await (i, updated) in group { result[i] = updated }
        }
        return result
    }

    private static func checkOne(_ item: AppUpdateItem) async -> AppUpdateItem {
        var it = item
        do {
            switch item.source {
            case .sparkle(let feed):
                let (data, response) = try await session.data(from: feed)
                if let code = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(code) {
                    it.state = .failed("Update-Server antwortet nicht (Fehler \(code))"); return it
                }
                let parser = AppcastParser()
                let xml = XMLParser(data: data)
                xml.delegate = parser
                xml.parse()
                let os = ProcessInfo.processInfo.operatingSystemVersion
                let osString = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
                let usable = parser.entries.filter { e in
                    e.channel == nil && (e.minOS.map { !VersionCompare.isNewer($0, than: osString) } ?? true)
                }
                guard let best = usable.max(by: { VersionCompare.isNewer($1.version ?? $1.short ?? "0", than: $0.version ?? $0.short ?? "0") }) else {
                    it.state = .failed("Update-Feed enthält keine Version"); return it
                }
                it.latest = best.short ?? best.version
                if let v = best.version {
                    it.state = VersionCompare.isNewer(v, than: item.installedBuild) ? .available : .current
                } else {
                    it.state = VersionCompare.isNewer(best.short ?? "0", than: item.installed) ? .available : .current
                }
                it.downloadURL = best.url.flatMap(URL.init(string:))
                it.notes = best.notes
            case .electronGitHub(let owner, let repo):
                let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest")!
                let (data, response) = try await session.data(from: url)
                if (response as? HTTPURLResponse)?.statusCode == 404 {
                    it.state = .failed("keine öffentlichen Releases auf GitHub"); return it
                }
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                guard let tag = json?["tag_name"] as? String else { it.state = .failed("GitHub liefert keine Release-Info"); return it }
                let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                it.latest = version
                it.state = VersionCompare.isNewer(version, than: item.installed) ? .available : .current
                it.downloadURL = (json?["html_url"] as? String).flatMap(URL.init(string:))
            case .electronGeneric(let base):
                let (data, response) = try await session.data(from: base.appendingPathComponent("latest-mac.yml"))
                if let code = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(code) {
                    it.state = .failed("Update-Server antwortet nicht (Fehler \(code))"); return it
                }
                let text = String(data: data, encoding: .utf8) ?? ""
                guard let line = text.split(separator: "\n").first(where: { $0.hasPrefix("version:") }) else {
                    it.state = .failed("Keine Versionsangabe"); return it
                }
                let version = line.dropFirst("version:".count).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "'\"")))
                it.latest = version
                it.state = VersionCompare.isNewer(version, than: item.installed) ? .available : .current
            default: break
            }
        } catch {
            it.state = .failed("Server nicht erreichbar")
        }
        return it
    }

    // App Store
    private struct StoreHit { let version: String; let notes: String? }

    private static func appStoreLookup(_ ids: [String]) async -> [String: StoreHit] {
        var hits: [String: StoreHit] = [:]
        let country = Locale.current.region?.identifier.lowercased() ?? "de"
        for chunk in stride(from: 0, to: ids.count, by: 50).map({ Array(ids[$0..<min($0 + 50, ids.count)]) }) {
            var comps = URLComponents(string: "https://itunes.apple.com/lookup")!
            comps.queryItems = [URLQueryItem(name: "id", value: chunk.joined(separator: ",")),
                                URLQueryItem(name: "country", value: country)]
            guard let url = comps.url, let response = try? await session.data(from: url),
                  let json = try? JSONSerialization.jsonObject(with: response.0) as? [String: Any],
                  let results = json["results"] as? [[String: Any]] else { continue }
            for r in results {
                guard let id = r["trackId"] as? Int, let v = r["version"] as? String else { continue }
                hits[String(id)] = StoreHit(version: v, notes: r["releaseNotes"] as? String)
            }
        }
        return hits
    }

    private static func spotlightAdamID(_ app: URL) -> String? {
        guard let item = MDItemCreateWithURL(nil, app as CFURL),
              let value = MDItemCopyAttribute(item, "kMDItemAppStoreAdamID" as CFString) else { return nil }
        if let n = value as? NSNumber { return n.stringValue }
        return value as? String
    }

    /// Apps mit eingebautem Updater (Electron/Squirrel, Sparkle ohne festen Feed) oder bekannten Hersteller-Updatern.
    private static func selfUpdater(_ app: URL, id: String) -> String? {
        let fw = FileUtils.children(of: app.appendingPathComponent("Contents/Frameworks")).map(\.lastPathComponent)
        if fw.contains("Squirrel.framework") { return "aktualisiert sich selbst (eingebauter Updater)" }
        if fw.contains("Sparkle.framework") { return "aktualisiert sich selbst (Sparkle)" }
        let known: [(String, String)] = [
            ("com.spotify.", "Spotify"), ("com.raycast.", "Raycast"), ("com.jetbrains.", "JetBrains Toolbox"),
            ("us.zoom.", "Zoom"), ("com.valvesoftware.", "Steam"), ("com.mojang.", "Minecraft Launcher"),
            ("com.logi.", "Logitech"), ("com.google.", "Google Software Update"), ("com.bluestacks.", "BlueStacks"),
            ("org.virtualbox.", "VirtualBox"), ("com.displaylink.", "DisplayLink"), ("com.fortinet.", "FortiClient"),
            ("com.omnissa.", "Omnissa"), ("com.vmware.", "VMware"), ("com.macpaw.", "MacPaw"),
            ("org.cryptomator", "Cryptomator"), ("net.ankiweb.", "Anki"), ("com.anthropic.", "Claude"),
        ]
        if let hit = known.first(where: { id.lowercased().hasPrefix($0.0.lowercased()) }) {
            return "aktualisiert sich selbst (\(hit.1))"
        }
        return nil
    }

    // Electron (electron-builder)
    private static func electronFeed(_ app: URL) -> UpdateSourceKind? {
        guard let text = try? String(contentsOf: app.appendingPathComponent("Contents/Resources/app-update.yml"), encoding: .utf8) else { return nil }
        var fields: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let kv = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "'\""))) }
            if kv.count == 2 { fields[kv[0]] = kv[1] }
        }
        if fields["provider"] == "github", let o = fields["owner"], let r = fields["repo"] {
            return .electronGitHub(owner: o, repo: r)
        }
        if fields["provider"] == "generic", let u = fields["url"], !u.isEmpty, let url = URL(string: u) {
            return .electronGeneric(base: url)
        }
        return nil
    }

    // Homebrew
    struct Cask { let token: String; let version: String; let outdated: Bool }

    static var brewPath: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// App-Name (z. B. „Firefox.app“) → Cask
    private static func homebrewCasks() -> [String: Cask] {
        guard let brew = brewPath else { return [:] }
        let out = ProtectionScanner.run(brew, ["info", "--cask", "--json=v2", "--installed"])
        guard let start = out.firstIndex(of: "{"),
              let json = try? JSONSerialization.jsonObject(with: Data(out[start...].utf8)) as? [String: Any],
              let casks = json["casks"] as? [[String: Any]] else { return [:] }
        var map: [String: Cask] = [:]
        for c in casks {
            guard let token = c["token"] as? String, let version = c["version"] as? String else { continue }
            let installed = c["installed"] as? String ?? ""
            let outdated = c["outdated"] as? Bool ?? (version != "latest" && installed != version)
            for a in c["artifacts"] as? [[String: Any]] ?? [] {
                for name in (a["app"] as? [Any] ?? []).compactMap({ $0 as? String }) {
                    map[(name as NSString).lastPathComponent] = Cask(token: token, version: version, outdated: outdated)
                }
            }
        }
        return map
    }

    static func brewUpgrade(_ token: String) -> (Bool, String) {
        guard let brew = brewPath else { return (false, "Homebrew nicht gefunden") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: brew)
        p.arguments = ["upgrade", "--cask", token]
        var env = ProcessInfo.processInfo.environment
        env["HOMEBREW_NO_ENV_HINTS"] = "1"
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (false, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus == 0, String(data: data, encoding: .utf8) ?? "")
    }
}

// MARK: - Store

@MainActor
@Observable
final class AppUpdatesStore {
    static let shared = AppUpdatesStore()

    var items: [AppUpdateItem] = []
    var isChecking = false
    var lastCheck: Date?
    var busy: URL?
    var message: String?

    var available: [AppUpdateItem] { items.filter { $0.state == .available } }
    var current: [AppUpdateItem] { items.filter { $0.state == .current } }
    var other: [AppUpdateItem] { items.filter { $0.state != .available && $0.state != .current } }

    func check() async {
        guard !isChecking else { return }
        isChecking = true
        message = nil
        let found = await Task.detached { AppUpdater.discover() }.value
        items = await AppUpdater.check(found)
        lastCheck = Date()
        isChecking = false
    }

    /// Startet das Update auf dem passenden Weg.
    func update(_ item: AppUpdateItem) async {
        switch item.source {
        case .appStore:
            if let url = item.storeURL { NSWorkspace.shared.open(url) }
        case .homebrew(let token):
            busy = item.url
            let r = await Task.detached { AppUpdater.brewUpgrade(token) }.value
            busy = nil
            message = r.0 ? "\(item.name) wurde mit Homebrew aktualisiert." : "Homebrew-Update fehlgeschlagen: \(r.1.suffix(200))"
            await check()
        case .sparkle:
            // Sparkle-Apps bieten das Update beim Start bzw. über „Nach Updates suchen …“ an.
            NSWorkspace.shared.openApplication(at: item.url, configuration: .init(), completionHandler: nil)
            message = "\(item.name) wurde geöffnet. Falls kein Update-Fenster erscheint: im App-Menü „Nach Updates suchen …“ wählen."
        default:
            if let url = item.downloadURL { NSWorkspace.shared.open(url) }
            else { NSWorkspace.shared.openApplication(at: item.url, configuration: .init(), completionHandler: nil) }
        }
    }
}
