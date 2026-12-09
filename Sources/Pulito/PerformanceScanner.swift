import AppKit
import Foundation
import Observation

// MARK: - Modelle

enum PerfStatus: Int, Comparable {
    case ok, info, warn, bad
    static func < (a: PerfStatus, b: PerfStatus) -> Bool { a.rawValue < b.rawValue }
    var label: String {
        switch self {
        case .ok: "in Ordnung"
        case .info: "Hinweis"
        case .warn: "prüfen"
        case .bad: "kritisch"
        }
    }
}

struct PerfCheck: Identifiable {
    let id: String
    let title: String
    let icon: String
    let status: PerfStatus
    let value: String
    let advice: String
}

/// Ein Programm mit allen seinen Hilfsprozessen zusammengefasst.
struct ProcessGroup: Identifiable {
    var id: String { name }
    let name: String
    var cpu: Double            // Prozent (100 = ein Kern)
    var memory: Int64          // Bytes
    var processes: Int
    var bundleURL: URL?        // gesetzt bei Apps
}

struct MaintenanceTask: Identifiable {
    let id: String
    let title: String
    let icon: String
    let detail: String
    let needsAdmin: Bool
    let command: String
}

extension PerfCheck: @unchecked Sendable {}
extension ProcessGroup: @unchecked Sendable {}

// MARK: - Scanner

enum PerformanceScanner {
    static func checks() -> [PerfCheck] {
        var list: [PerfCheck] = []

        // Speicherdruck (wie die Farbe in der Aktivitätsanzeige)
        let pressure = sysctlInt("kern.memorystatus_vm_pressure_level")
        let (pStatus, pText): (PerfStatus, String) = switch pressure {
        case 4: (.bad, "kritisch (rot)")
        case 2: (.warn, "erhöht (gelb)")
        default: (.ok, "normal (grün)")
        }
        list.append(PerfCheck(id: "pressure", title: "Speicherdruck", icon: "memorychip", status: pStatus, value: pText,
                              advice: pStatus == .ok ? "Genug Arbeitsspeicher frei." : "Programme mit viel Speicher beenden (siehe unten) oder den Mac neu starten."))

        // Auslagerung
        let swap = swapUsed()
        let swapStatus: PerfStatus = swap > 4_000_000_000 ? .bad : swap > 1_000_000_000 ? .warn : .ok
        list.append(PerfCheck(id: "swap", title: "Auslagerung (Swap)", icon: "arrow.left.arrow.right", status: swapStatus,
                              value: FileUtils.format(swap),
                              advice: swapStatus == .ok ? "Kaum ausgelagert." : "Der Mac lagert Arbeitsspeicher auf die SSD aus – das bremst. Speicherhungrige Programme schließen oder neu starten."))

        // Laufzeit seit Neustart
        let uptime = Date().timeIntervalSince(bootTime())
        let days = Int(uptime / 86_400)
        let upStatus: PerfStatus = days >= 14 ? .warn : days >= 7 ? .info : .ok
        let upText = days > 0 ? "\(days) Tag\(days == 1 ? "" : "e")" : "\(Int(uptime / 3600)) Std."
        list.append(PerfCheck(id: "uptime", title: "Seit dem letzten Neustart", icon: "clock.arrow.circlepath", status: upStatus,
                              value: upText,
                              advice: upStatus == .ok ? "Kürzlich neu gestartet." : "Ein Neustart räumt Speicher auf, beendet hängende Hintergrundprozesse und installiert ausstehende Updates."))

        // Freier Speicherplatz
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys), let total = v.volumeTotalCapacity, total > 0 {
            let free = v.volumeAvailableCapacityForImportantUsage ?? 0
            let pct = Double(free) / Double(total) * 100
            let st: PerfStatus = pct < 5 ? .bad : pct < 15 ? .warn : .ok
            list.append(PerfCheck(id: "disk", title: "Freier Speicherplatz", icon: "internaldrive", status: st,
                                  value: "\(FileUtils.format(free)) (\(Int(pct)) %)",
                                  advice: st == .ok ? "Genug Platz für Updates und Auslagerung." : "macOS braucht freien Platz für Updates, Caches und Auslagerung. Systemmüll, große Dateien und Cloud aufräumen."))
        }

        // Temperatur
        let thermal = ProcessInfo.processInfo.thermalState
        let (tStatus, tText): (PerfStatus, String) = switch thermal {
        case .critical: (.bad, "kritisch")
        case .serious: (.warn, "hoch – Leistung wird gedrosselt")
        case .fair: (.ok, "leicht erhöht")
        default: (.ok, "normal")
        }
        list.append(PerfCheck(id: "thermal", title: "Temperatur", icon: "thermometer.medium", status: tStatus, value: tText,
                              advice: tStatus == .ok ? "Keine Drosselung." : "Der Mac drosselt, um abzukühlen. Rechenintensive Programme beenden, Lüftungsschlitze freihalten."))

        // Stromsparmodus
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            list.append(PerfCheck(id: "lowpower", title: "Stromsparmodus", icon: "battery.25", status: .info, value: "an",
                                  advice: "Der Mac arbeitet bewusst langsamer, um Strom zu sparen. Ausschalten unter Systemeinstellungen › Batterie."))
        }

        // Hintergrunddienste
        let services = LaunchScanner.scan().filter { !$0.disabled }
        let svcStatus: PerfStatus = services.count > 40 ? .warn : services.count > 25 ? .info : .ok
        list.append(PerfCheck(id: "services", title: "Hintergrunddienste von Apps", icon: "gearshape.2", status: svcStatus,
                              value: "\(services.count)",
                              advice: svcStatus == .ok ? "Überschaubar." : "Viele Dienste laufen im Hintergrund mit. Nicht benötigte Apps deinstallieren oder unter Autostart prüfen."))

        // Spotlight
        let md = ProtectionScanner.run("/usr/bin/mdutil", ["-s", "/"])
        let indexing = md.contains("enabled")
        list.append(PerfCheck(id: "spotlight", title: "Spotlight-Index", icon: "magnifyingglass", status: indexing ? .ok : .info,
                              value: indexing ? "aktiv" : "aus",
                              advice: indexing ? "Suche funktioniert normal." : "Spotlight ist ausgeschaltet – Suche in Finder und Mail ist eingeschränkt."))
        return list
    }

    /// Alle Prozesse, nach App zusammengefasst.
    static func processGroups() -> [ProcessGroup] {
        let out = ProtectionScanner.run("/bin/ps", ["-Ao", "pid=,pcpu=,rss=,comm="])
        var groups: [String: ProcessGroup] = [:]
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")), let rss = Int64(parts[2]) else { continue }
            let path = String(parts[3])
            var name = (path as NSString).lastPathComponent
            var bundle: URL?
            if let r = path.range(of: ".app/") {
                let appPath = String(path[..<r.lowerBound]) + ".app"
                bundle = URL(fileURLWithPath: appPath)
                name = (appPath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
            }
            var g = groups[name] ?? ProcessGroup(name: name, cpu: 0, memory: 0, processes: 0, bundleURL: bundle)
            g.cpu += cpu
            g.memory += rss * 1024
            g.processes += 1
            groups[name] = g
        }
        // Pulito misst sich nicht selbst mit.
        let own = Bundle.main.bundleURL.standardizedFileURL
        return groups.values.filter { $0.bundleURL?.standardizedFileURL != own }
    }

    static let tasks: [MaintenanceTask] = [
        MaintenanceTask(id: "dns", title: "DNS-Cache leeren", icon: "network",
                        detail: "Hilft, wenn Webseiten nicht laden oder auf alte Adressen zeigen.",
                        needsAdmin: true, command: "dscacheutil -flushcache; killall -HUP mDNSResponder"),
        MaintenanceTask(id: "purge", title: "Arbeitsspeicher freigeben", icon: "memorychip",
                        detail: "Leert zwischengespeicherte Daten im RAM. macOS verwaltet das meist selbst – hilft nur bei hohem Speicherdruck kurzfristig.",
                        needsAdmin: true, command: "/usr/sbin/purge"),
        MaintenanceTask(id: "quicklook", title: "Vorschau-Cache zurücksetzen", icon: "eye",
                        detail: "Hilft, wenn Vorschaubilder im Finder falsch oder leer sind.",
                        needsAdmin: false, command: "qlmanage -r cache >/dev/null; qlmanage -r >/dev/null"),
        MaintenanceTask(id: "launchservices", title: "„Öffnen mit“-Liste neu aufbauen", icon: "list.bullet.rectangle",
                        detail: "Entfernt doppelte oder alte Einträge im Menü „Öffnen mit“ und falsche App-Zuordnungen.",
                        needsAdmin: false, command: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -gc -r -domain local -domain system -domain user"),
        MaintenanceTask(id: "fonts", title: "Schriften-Cache leeren", icon: "textformat",
                        detail: "Hilft bei falsch dargestellten Schriften. Wirkt nach dem nächsten Neustart. Selbst deaktivierte Schriften und außerhalb der Schriftordner aktivierte Schriften musst du danach neu einstellen.",
                        needsAdmin: false, command: "atsutil databases -removeUser"),
        MaintenanceTask(id: "dockfinder", title: "Finder und Dock neu starten", icon: "dock.rectangle",
                        detail: "Hilft, wenn Finder oder Dock hängen oder falsche Symbole zeigen.",
                        needsAdmin: false, command: "killall Dock; killall Finder"),
        MaintenanceTask(id: "snapshots", title: "Lokale Time-Machine-Schnappschüsse ausdünnen", icon: "clock.arrow.2.circlepath",
                        detail: "Gibt Platz frei, den lokale Time-Machine-Schnappschüsse belegen. Backups auf dem Backup-Laufwerk bleiben unberührt.",
                        needsAdmin: false, command: "tmutil thinlocalsnapshots / 999999999999 4"),
        MaintenanceTask(id: "spotlight", title: "Spotlight-Index neu aufbauen", icon: "magnifyingglass",
                        detail: "Hilft, wenn die Suche Dateien nicht findet. Der Mac indiziert danach eine Weile im Hintergrund und ist etwas langsamer.",
                        needsAdmin: true, command: "mdutil -E /"),
    ]

    // Hilfen
    static func sysctlInt(_ name: String) -> Int {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname(name, &value, &size, nil, 0)
        return Int(value)
    }

    static func swapUsed() -> Int64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return Int64(usage.xsu_used)
    }

    static func bootTime() -> Date {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        sysctlbyname("kern.boottime", &tv, &size, nil, 0)
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
    }
}

// MARK: - Store

@MainActor
@Observable
final class PerformanceStore {
    static let shared = PerformanceStore()

    var checks: [PerfCheck] = []
    var groups: [ProcessGroup] = []
    var isScanning = false
    var lastScan: Date?
    var running: String?
    var message: String?

    var topCPU: [ProcessGroup] { Array(groups.sorted { $0.cpu > $1.cpu }.prefix(8)) }
    var topMemory: [ProcessGroup] { Array(groups.sorted { $0.memory > $1.memory }.prefix(8)) }
    var problemCount: Int { checks.filter { $0.status >= .warn }.count }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        let (c, g) = await Task.detached { (PerformanceScanner.checks(), PerformanceScanner.processGroups()) }.value
        checks = c
        groups = g
        lastScan = Date()
        isScanning = false
    }

    func refreshProcesses() async {
        groups = await Task.detached { PerformanceScanner.processGroups() }.value
    }

    func lastRun(_ task: MaintenanceTask) -> Date? {
        UserDefaults.standard.object(forKey: "maintenance.lastRun.\(task.id)") as? Date
    }

    func run(_ task: MaintenanceTask) async {
        running = task.id
        message = nil
        var ok = false
        var output = ""
        if task.needsAdmin {
            // macOS fragt selbst nach dem Passwort (eigenes Systemfenster).
            let script = "do shell script \"\(task.command)\" with administrator privileges"
            var error: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&error)
            ok = error == nil
            if let error, (error[NSAppleScript.errorNumber] as? Int) == -128 {
                running = nil
                message = "Abgebrochen."
                return
            }
            output = (error?[NSAppleScript.errorMessage] as? String) ?? ""
        } else {
            let cmd = task.command
            let result = await Task.detached { () -> (Int32, String) in
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/sh")
                p.arguments = ["-c", cmd]
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = pipe
                do { try p.run() } catch { return (-1, error.localizedDescription) }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
            }.value
            // killall meldet einen Fehler, wenn ein Prozess gerade nicht läuft – das ist kein Problem.
            ok = result.0 == 0 || task.id == "dockfinder"
            output = result.1
        }
        running = nil
        if ok {
            UserDefaults.standard.set(Date(), forKey: "maintenance.lastRun.\(task.id)")
            message = "„\(task.title)“ erledigt."
        } else {
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
            message = "„\(task.title)“ ging nicht" + (detail.isEmpty ? "." : ": \(detail.prefix(160))")
        }
    }

    /// Beendet eine App (nur Apps mit Fenster, nie Pulito selbst).
    func quit(_ group: ProcessGroup) {
        guard let url = group.bundleURL else { return }
        NSWorkspace.shared.runningApplications
            .filter { $0.bundleURL == url && $0 != NSRunningApplication.current }
            .forEach { $0.terminate() }
        Task {
            try? await Task.sleep(for: .seconds(2))
            await refreshProcesses()
        }
    }

    static func isQuittable(_ group: ProcessGroup) -> Bool {
        guard let url = group.bundleURL else { return false }
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL == url && $0.activationPolicy == .regular && $0 != NSRunningApplication.current
        }
    }
}
