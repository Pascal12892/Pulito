import AppKit
import Foundation
import Observation
import Security

// MARK: - Modelle

enum Severity: Int, Comparable {
    case info, warning, danger
    static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .info: "Hinweis"
        case .warning: "Verdächtig"
        case .danger: "Bedrohung"
        }
    }
}

struct Finding: Identifiable {
    let id = UUID()
    let severity: Severity
    let title: String
    let detail: String
    /// Datei, die man entfernen kann (Plist eines Dienstes, App …).
    let url: URL?
    /// Zusätzlich zu entfernen, z. B. das Programm hinter einem Dienst.
    var extra: [URL] = []
    var launchLabel: String? = nil
    var isUserLaunchItem = false
}

struct SecurityCheck: Identifiable {
    let id: String
    let title: String
    let ok: Bool
    let detail: String
    let settingsURL: String?
}

// MARK: - Signaturen

enum SignatureStatus {
    case apple, appStore, notarized, developerID(String), adhoc, unsigned, invalid, missing

    var isTrusted: Bool {
        switch self {
        case .apple, .appStore, .notarized: true
        default: false
        }
    }

    var text: String {
        switch self {
        case .apple: "von Apple"
        case .appStore: "aus dem App Store"
        case .notarized: "notarisiert"
        case .developerID(let t): "signiert (Team \(t)), nicht notarisiert"
        case .adhoc: "nur lokal signiert"
        case .unsigned: "nicht signiert"
        case .invalid: "Signatur ungültig – Datei wurde verändert"
        case .missing: "Datei fehlt"
        }
    }
}

enum CodeSignature {
    private static let flags = SecCSFlags(rawValue: SecCSFlags.RawValue(kSecCSDoNotValidateResources))

    static func check(_ input: URL) -> SignatureStatus {
        guard FileManager.default.fileExists(atPath: input.path) else { return .missing }
        // Verknüpfungen auflösen; liegt das Programm in einem App-Paket (…app/Contents/MacOS/x),
        // das Paket prüfen – sonst meldet die Prüfung fälschlich „verändert“.
        var url = input.resolvingSymlinksInPath()
        let parts = url.pathComponents
        if let i = parts.lastIndex(where: { $0.hasSuffix(".app") || $0.hasSuffix(".bundle") || $0.hasSuffix(".xpc") }),
           parts.count > i + 2, parts[i + 1] == "Contents", parts[i + 2] == "MacOS" {
            url = URL(fileURLWithPath: NSString.path(withComponents: Array(parts[...i])))
        }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return .invalid }
        let status = SecStaticCodeCheckValidity(code, flags, nil)
        if status == errSecCSUnsigned { return .unsigned }
        guard status == errSecSuccess else { return .invalid }
        if satisfies(code, "anchor apple") { return .apple }
        if satisfies(code, "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.9] exists") { return .appStore }
        if satisfies(code, "notarized") { return .notarized }
        var info: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: SecCSFlags.RawValue(kSecCSSigningInformation)), &info)
        let dict = info as? [String: Any] ?? [:]
        if let team = dict[kSecCodeInfoTeamIdentifier as String] as? String, satisfies(code, "anchor apple generic") {
            return .developerID(team)
        }
        return .adhoc
    }

    private static func satisfies(_ code: SecStaticCode, _ requirement: String) -> Bool {
        var req: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &req) == errSecSuccess, let req else { return false }
        return SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess
    }
}

// MARK: - Scanner

enum ProtectionScanner {
    /// Namen bekannter Adware- und Scareware-Familien für macOS (öffentlich dokumentiert).
    /// Kein Ersatz für eine Virensignatur-Datenbank, findet aber die häufigsten Plagegeister.
    static let knownThreats: [(pattern: String, name: String)] = [
        ("pirrit", "Pirrit (Adware)"), ("genieo", "Genieo (Adware)"), ("vsearch", "VSearch (Adware)"),
        ("bundlore", "Bundlore (Adware)"), ("adload", "Adload (Adware)"), ("shlayer", "Shlayer (Trojaner)"),
        ("crossrider", "Crossrider (Adware)"), ("spigot", "Spigot (Adware)"), ("searchbaron", "Search Baron (Browser-Hijacker)"),
        ("searchmine", "SearchMine (Browser-Hijacker)"), ("safefinder", "Safe Finder (Browser-Hijacker)"),
        ("maxofferdeal", "MaxOfferDeal (Adware)"), ("mackeeper", "MacKeeper (Scareware)"),
        ("advancedmaccleaner", "Advanced Mac Cleaner (Scareware)"), ("advanced mac cleaner", "Advanced Mac Cleaner (Scareware)"),
        ("macautofixer", "Mac Auto Fixer (Scareware)"), ("mac auto fixer", "Mac Auto Fixer (Scareware)"),
        ("mughthesec", "Mughthesec (Adware)"), ("installmac", "InstallMac (Adware-Installer)"),
        ("mplayerx", "MPlayerX-Bundle (Adware)"), ("smartsearch", "SmartSearch (Browser-Hijacker)"),
        ("operativeeng", "OperativeEng (Adware)"), ("searchpulse", "SearchPulse (Browser-Hijacker)"),
        ("silver sparrow", "Silver Sparrow (Malware)"), ("updater.agent.v6", "Silver Sparrow (Malware)"),
        ("xcsset", "XCSSET (Malware)"), ("cdds.plist", "XLoader/CDDS (Malware)"),
    ]

    static func threat(in text: String) -> String? {
        let t = text.lowercased()
        return knownThreats.first { t.contains($0.pattern) }?.name
    }

    /// Orte, an denen normale Programme nichts zu suchen haben.
    private static let oddPlaces = ["/tmp/", "/private/tmp/", "/var/tmp/", "/private/var/tmp/", "/Users/Shared/"]
    /// Paketmanager signieren nur lokal – dort ist „nur lokal signiert“ normal.
    private static let packageManagers = ["/opt/homebrew/", "/usr/local/Cellar/", "/usr/local/opt/", "/opt/local/", "/nix/"]

    // Sicherheitseinstellungen
    static func checks() -> [SecurityCheck] {
        var list: [SecurityCheck] = []

        let gk = run("/usr/sbin/spctl", ["--status"])
        list.append(SecurityCheck(id: "gatekeeper", title: "Gatekeeper",
                                  ok: gk.contains("enabled"),
                                  detail: gk.contains("enabled") ? "Nur geprüfte Apps dürfen starten." : "Ausgeschaltet – jede App darf ungeprüft starten.",
                                  settingsURL: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"))

        let sip = run("/usr/bin/csrutil", ["status"])
        list.append(SecurityCheck(id: "sip", title: "Systemintegritätsschutz (SIP)",
                                  ok: sip.contains("enabled"),
                                  detail: sip.contains("enabled") ? "Systemdateien sind vor Veränderung geschützt." : "Ausgeschaltet – Systemdateien sind ungeschützt.",
                                  settingsURL: nil))

        let fv = run("/usr/bin/fdesetup", ["status"])
        let fvOn = fv.contains("On")
        list.append(SecurityCheck(id: "filevault", title: "FileVault",
                                  ok: fvOn,
                                  detail: fvOn ? "Das Startvolume ist verschlüsselt." : "Aus – bei Verlust des Mac sind die Daten lesbar.",
                                  settingsURL: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?FileVault"))

        let fw = run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])
        let fwOn = fw.contains("enabled") || fw.contains("State = 1") || fw.contains("State = 2")
        list.append(SecurityCheck(id: "firewall", title: "Firewall",
                                  ok: fwOn,
                                  detail: fwOn ? "Eingehende Verbindungen werden kontrolliert." : "Aus – empfohlen vor allem in fremden WLANs.",
                                  settingsURL: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall"))

        let xp = URL(fileURLWithPath: "/Library/Apple/System/Library/CoreServices/XProtect.bundle")
        let xpInfo = NSDictionary(contentsOf: xp.appendingPathComponent("Contents/Info.plist"))
        let xpVersion = xpInfo?["CFBundleShortVersionString"] as? String ?? "?"
        let xpDate = (try? xp.appendingPathComponent("Contents/Info.plist").resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let xpFresh = xpDate.map { Date().timeIntervalSince($0) < 60 * 86_400 } ?? false
        let dateText = xpDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "unbekannt"
        list.append(SecurityCheck(id: "xprotect", title: "XProtect (Apples Virenschutz)",
                                  ok: xpFresh,
                                  detail: "Version \(xpVersion), Stand \(dateText)" + (xpFresh ? "." : " – länger nicht aktualisiert."),
                                  settingsURL: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"))

        let su = run("/usr/bin/defaults", ["read", "/Library/Preferences/com.apple.SoftwareUpdate", "CriticalUpdateInstall"])
        let suOn = !su.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("0")
        list.append(SecurityCheck(id: "secupdates", title: "Automatische Sicherheitsupdates",
                                  ok: suOn,
                                  detail: suOn ? "Sicherheitsupdates und XProtect-Daten werden automatisch geladen." : "Aus – Sicherheitsupdates kommen nicht von selbst.",
                                  settingsURL: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"))
        return list
    }

    // Funde
    static func scan(progress: @escaping @Sendable (String) -> Void) -> [Finding] {
        var findings: [Finding] = []
        progress("Hintergrunddienste …")
        findings += scanLaunchItems()
        progress("Programme …")
        findings += scanApps()
        progress("Library-Ordner …")
        findings += scanLibrary()
        progress("Konfigurationsprofile …")
        findings += scanProfiles()
        return findings.sorted { $0.severity > $1.severity }
    }

    private static func scanLaunchItems() -> [Finding] {
        var out: [Finding] = []
        for item in LaunchScanner.scan() {
            let program = item.program
            let haystack = item.label + " " + program + " " + item.url.lastPathComponent
            let where_ = "\(item.scope): \(item.url.path.replacingOccurrences(of: FileUtils.home.path, with: "~"))"
            if let threat = threat(in: haystack) {
                out.append(Finding(severity: .danger, title: "\(threat): \(item.label)",
                                   detail: "Bekannte Schadsoftware startet im Hintergrund.\n\(where_)",
                                   url: item.url, extra: programURL(program).map { [$0] } ?? [],
                                   launchLabel: item.label, isUserLaunchItem: item.isUser))
                continue
            }
            guard program.hasPrefix("/") else { continue }
            let pURL = URL(fileURLWithPath: program)
            if oddPlaces.contains(where: { program.hasPrefix($0) }) {
                out.append(Finding(severity: .warning, title: "Dienst startet aus ungewöhnlichem Ordner: \(item.label)",
                                   detail: "Programm liegt in \(pURL.deletingLastPathComponent().path) – typisch für Schadsoftware.\n\(where_)",
                                   url: item.url, extra: [pURL], launchLabel: item.label, isUserLaunchItem: item.isUser))
                continue
            }
            if pURL.pathComponents.contains(where: { $0.hasPrefix(".") && $0.count > 1 }) {
                out.append(Finding(severity: .warning, title: "Dienst startet verstecktes Programm: \(item.label)",
                                   detail: "\(program)\n\(where_)",
                                   url: item.url, extra: [pURL], launchLabel: item.label, isUserLaunchItem: item.isUser))
                continue
            }
            let sig = CodeSignature.check(pURL)
            switch sig {
            case .missing:
                out.append(Finding(severity: .info, title: "Verwaister Dienst: \(item.label)",
                                   detail: "Das Programm existiert nicht mehr (\(program)). Der Eintrag kann weg.\n\(where_)",
                                   url: item.url, launchLabel: item.label, isUserLaunchItem: item.isUser))
            case .unsigned, .invalid, .adhoc:
                if packageManagers.contains(where: { program.hasPrefix($0) }) { continue }
                let sev: Severity = sig == .adhoc ? .info : .warning
                out.append(Finding(severity: sev, title: "Dienst mit unsicherer Signatur: \(item.label)",
                                   detail: "Programm ist \(sig.text).\n\(program)\n\(where_)",
                                   url: item.url, extra: [pURL], launchLabel: item.label, isUserLaunchItem: item.isUser))
            default: break
            }
        }
        return out
    }

    private static func scanApps() -> [Finding] {
        var out: [Finding] = []
        let own = Bundle.main.bundleIdentifier
        for app in AppScanner.installedApps() where app.bundleID != own {
            if let threat = threat(in: app.name + " " + app.bundleID) {
                out.append(Finding(severity: .danger, title: "\(threat): \(app.name)",
                                   detail: "Bekannte Adware/Scareware als App installiert.\n\(app.url.path)", url: app.url))
                continue
            }
            let sig = CodeSignature.check(app.url)
            switch sig {
            case .invalid:
                out.append(Finding(severity: .warning, title: "App wurde verändert: \(app.name)",
                                   detail: "Die Signatur passt nicht mehr zum Inhalt. Neu laden oder entfernen.\n\(app.url.path)", url: app.url))
            case .unsigned:
                out.append(Finding(severity: .info, title: "App ohne Signatur: \(app.name)",
                                   detail: "Herkunft nicht überprüfbar. Bei älteren Entwickler-Tools üblich – nur ein Problem, wenn du die App nicht kennst.\n\(app.url.path)", url: app.url))
            case .adhoc, .developerID:
                out.append(Finding(severity: .info, title: "Nicht von Apple geprüft: \(app.name)",
                                   detail: "App ist \(sig.text). Bei selbst gebauten oder älteren Apps normal.\n\(app.url.path)", url: app.url))
            default: break
            }
        }
        return out
    }

    private static func scanLibrary() -> [Finding] {
        var out: [Finding] = []
        let lib = FileUtils.home.appendingPathComponent("Library")
        let dirs = [lib.appendingPathComponent("Application Support"), URL(fileURLWithPath: "/Library/Application Support"),
                    lib.appendingPathComponent("Safari/Extensions")]
        for dir in dirs {
            for child in FileUtils.children(of: dir) {
                if let threat = threat(in: child.lastPathComponent) {
                    out.append(Finding(severity: .danger, title: "\(threat): Reste gefunden",
                                       detail: child.path.replacingOccurrences(of: FileUtils.home.path, with: "~"), url: child))
                }
            }
        }
        return out
    }

    private static func scanProfiles() -> [Finding] {
        let text = run("/usr/bin/profiles", ["list"])
        guard text.contains("profileIdentifier") else { return [] }
        let ids = text.components(separatedBy: "\n").compactMap { line -> String? in
            guard let r = line.range(of: "profileIdentifier:") else { return nil }
            return line[r.upperBound...].trimmingCharacters(in: .whitespaces)
        }
        return ids.map { id in
            let threat = threat(in: id)
            return Finding(severity: threat != nil ? .danger : .info,
                           title: threat.map { "\($0): Konfigurationsprofil" } ?? "Konfigurationsprofil installiert: \(id)",
                           detail: "Profile können Browser-Startseite, Suchmaschine oder Zertifikate vorgeben. Wenn du es nicht kennst (z. B. von Arbeit oder Schule), in den Systemeinstellungen › Allgemein › Geräteverwaltung entfernen.",
                           url: nil)
        }
    }

    private static func programURL(_ program: String) -> URL? {
        guard program.hasPrefix("/"), !program.hasPrefix("/usr/"), !program.hasPrefix("/bin/"),
              !program.hasPrefix("/System/") else { return nil }
        return URL(fileURLWithPath: program)
    }

    static func run(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

extension SignatureStatus: Equatable {}

// MARK: - Store

@MainActor
@Observable
final class ProtectionStore {
    static let shared = ProtectionStore()

    var checks: [SecurityCheck] = []
    var findings: [Finding] = []
    var isScanning = false
    var progress = ""
    var lastScan: Date?
    var message: String?

    var threatCount: Int { findings.filter { $0.severity >= .warning }.count }
    var problemChecks: Int { checks.filter { !$0.ok }.count }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        message = nil
        progress = "Sicherheitseinstellungen …"
        checks = await Task.detached { ProtectionScanner.checks() }.value
        findings = await Task.detached {
            ProtectionScanner.scan { text in Task { @MainActor in ProtectionStore.shared.progress = text } }
        }.value
        lastScan = Date()
        isScanning = false
    }

    func remove(_ f: Finding) async {
        guard let url = f.url else { return }
        if f.isUserLaunchItem, f.launchLabel != nil {
            _ = await Task.detached {
                ProtectionScanner.run("/bin/launchctl", ["bootout", "gui/\(getuid())", url.path])
            }.value
        }
        let r = await FileUtils.moveToTrash([url] + f.extra)
        if r.failed.isEmpty {
            findings.removeAll { $0.id == f.id }
            message = "Entfernt und in den Papierkorb verschoben." + (f.launchLabel != nil && !f.isUserLaunchItem ? " Wirkt ab dem nächsten Neustart." : "")
        } else {
            message = "Konnte nicht alles entfernen (\(r.failed.map(\.lastPathComponent).joined(separator: ", "))). Eventuell fehlen Rechte."
        }
    }
}
