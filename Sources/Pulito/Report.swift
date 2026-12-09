import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Große Dateien (Zustand, damit der Bericht darauf zugreifen kann)

@MainActor
@Observable
final class LargeFilesStore {
    static let shared = LargeFilesStore()

    var items: [CleanItem] = []
    var minMB = 500
    var age = 0
    var isScanning = false
    var hasScanned = false
    var message: String?

    var selectedSize: Int64 { items.filter(\.selected).reduce(0) { $0 + $1.size } }
    var total: Int64 { items.reduce(0) { $0 + $1.size } }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        message = nil
        let min = Int64(minMB) * 1_000_000, days = age == 0 ? nil : age
        items = await Task.detached { LargeFileScanner.scan(minSize: min, olderThanDays: days) }.value
        isScanning = false
        hasScanned = true
    }

    func remove() async {
        let sel = items.filter(\.selected).map(\.url)
        let r = await FileUtils.moveToTrash(sel)
        message = "\(r.moved) Dateien in den Papierkorb verschoben" + (r.failed.isEmpty ? "." : ", \(r.failed.count) fehlgeschlagen.")
        items.removeAll { $0.selected && !r.failed.contains($0.url) }
    }
}

// MARK: - Bericht

enum ReportSection: CaseIterable {
    case performance, speed, updates, protection, junk, cloud, large, startup
}

/// Momentaufnahme der Scan-Ergebnisse, damit der Bericht im Hintergrund gebaut werden kann.
private struct ReportSnapshot: Sendable {
    var sections: [ReportSection]
    var junk: [JunkCategory]?
    var checks: [SecurityCheck]?
    var findings: [Finding] = []
    var protectionDate: Date?
    var large: [CleanItem]?
    var cloud: [CloudProvider]?
    var cloudAge = 0
    var perfChecks: [PerfCheck]?
    var perfCPU: [ProcessGroup] = []
    var perfMemory: [ProcessGroup] = []
    var updates: [AppUpdateItem]?
    var speed: [SpeedResult] = []
    var largeMinMB = 0
    var largeAge = 0
    var diskFree: Int64 = 0
    var diskTotal: Int64 = 0
    var memUsed: UInt64 = 0
    var memTotal: UInt64 = 0
}

extension JunkCategory: @unchecked Sendable {}
extension SecurityCheck: @unchecked Sendable {}
extension Finding: @unchecked Sendable {}
extension CleanItem: @unchecked Sendable {}

@MainActor
enum Report {
    static func build(_ sections: [ReportSection]) async -> String {
        let junk = JunkStore.shared, prot = ProtectionStore.shared, large = LargeFilesStore.shared, mon = SystemMonitor.shared
        let snap = ReportSnapshot(
            sections: sections,
            junk: junk.hasScanned ? junk.categories : nil,
            checks: prot.lastScan != nil ? prot.checks : nil,
            findings: prot.findings,
            protectionDate: prot.lastScan,
            large: large.hasScanned ? large.items : nil,
            cloud: CloudStore.shared.hasScanned ? CloudStore.shared.providers : nil,
            cloudAge: CloudStore.shared.age,
            perfChecks: PerformanceStore.shared.lastScan != nil ? PerformanceStore.shared.checks : nil,
            perfCPU: PerformanceStore.shared.topCPU,
            perfMemory: PerformanceStore.shared.topMemory,
            updates: AppUpdatesStore.shared.lastCheck != nil ? AppUpdatesStore.shared.items : nil,
            speed: SpeedStore.shared.history,
            largeMinMB: large.minMB, largeAge: large.age,
            diskFree: mon.diskFree, diskTotal: mon.diskTotal,
            memUsed: mon.memUsed, memTotal: mon.memTotal)
        return await Task.detached { ReportBuilder.markdown(snap) }.value
    }
}

private enum ReportBuilder {
    static let maxPerList = 40

    static func markdown(_ s: ReportSnapshot) -> String {
        var md = "# Pulito-Bericht\n\n"
        md += "- **Erstellt:** \(Date().formatted(date: .long, time: .shortened))\n"
        md += "- **Mac:** \(sysctl("hw.model")) · \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        md += "- **Festplatte:** \(FileUtils.format(s.diskFree)) frei von \(FileUtils.format(s.diskTotal))\n"
        md += "- **Arbeitsspeicher:** \(FileUtils.format(Int64(s.memUsed))) belegt von \(FileUtils.format(Int64(s.memTotal)))\n"
        md += "- **Pfade:** Der Benutzerordner ist als `~` abgekürzt.\n\n"

        md += """
        ## Anleitung für die KI

        Dieser Bericht stammt von **Pulito**, einer Aufräum- und Schutz-App für macOS. Bitte hilf mir, die Einträge zu verstehen:

        1. Erkläre bei jedem Eintrag kurz, **was er ist** und **zu welcher App oder welchem Dienst** er gehört.
        2. Sag, ob ich ihn **gefahrlos löschen** kann, ob er danach **neu angelegt** wird und was beim Löschen passiert.
        3. Markiere alles, was **verdächtig oder unbekannt** wirkt, und begründe kurz, warum.
        4. Fasse am Ende zusammen: was ich **bedenkenlos aufräumen** kann, wo ich **vorsichtig** sein sollte und was ich mir **genauer ansehen** sollte.

        Antworte auf Deutsch, gern als Tabelle. Wenn du dir bei einem Eintrag nicht sicher bist, sag das, statt zu raten.


        """

        for section in s.sections {
            switch section {
            case .protection: md += protection(s)
            case .junk: md += junk(s)
            case .large: md += large(s)
            case .cloud: md += cloud(s)
            case .performance: md += performance(s)
            case .updates: md += updates(s)
            case .speed: md += speed(s)
            case .startup: md += startup()
            }
        }
        md += "---\n_Erstellt mit Pulito. Es wurden nur Namen, Pfade, Größen und Signaturen gelesen – keine Dateiinhalte._\n"
        return md
    }

    // Schutz
    private static func protection(_ s: ReportSnapshot) -> String {
        var md = "## Schutzscan\n\n"
        guard let checks = s.checks else { return md + "_Nicht durchgeführt._\n\n" }
        if let d = s.protectionDate { md += "Stand: \(d.formatted(date: .abbreviated, time: .shortened))\n\n" }
        md += "### Sicherheitseinstellungen\n\n| Einstellung | Status | Details |\n|---|---|---|\n"
        for c in checks { md += "| \(cell(c.title)) | \(c.ok ? "✅ in Ordnung" : "⚠️ prüfen") | \(cell(c.detail)) |\n" }
        md += "\n### Funde\n\n"
        if s.findings.isEmpty { return md + "Keine Funde.\n\n" }
        md += "| Stufe | Fund | Details |\n|---|---|---|\n"
        for f in s.findings { md += "| \(f.severity.label) | \(cell(f.title)) | \(cell(f.detail)) |\n" }
        return md + "\n"
    }

    // Systemmüll
    private static func junk(_ s: ReportSnapshot) -> String {
        var md = "## Systemmüll\n\n"
        guard let cats = s.junk else { return md + "_Nicht geprüft._\n\n" }
        let total = cats.reduce(0) { $0 + $1.total }
        md += "Gesamt: **\(FileUtils.format(total))**\n\n"
        for c in cats where !c.items.isEmpty {
            md += "### \(c.title) – \(FileUtils.format(c.total)), \(c.items.count) Einträge\n\n_\(c.detail)_\n\n"
            md += itemTable(c.items, withDate: false)
        }
        return md
    }

    // Internet
    private static func speed(_ s: ReportSnapshot) -> String {
        var md = "## Internetverbindung\n\n"
        guard let r = s.speed.first else { return md + "_Nicht gemessen._\n\n" }
        md += "Letzte Messung (\(r.date.formatted(date: .abbreviated, time: .shortened)), Apple-Messserver, macOS networkQuality):\n\n"
        md += "| Wert | Ergebnis |\n|---|---|\n"
        md += String(format: "| Download | %.1f Mbit/s |\n| Upload | %.1f Mbit/s |\n| Latenz (Leerlauf) | %.0f ms |\n", r.download, r.upload, r.latency)
        md += String(format: "| Reaktionsfähigkeit unter Last | %.0f RPM (%@) |\n", r.responsiveness, r.responsivenessLabel)
        md += "| Verbindung | \(r.connection)"
        if let rssi = r.wifiRSSI { md += ", Signal \(rssi) dBm (\(r.signalLabel ?? ""))" }
        if let rate = r.wifiRate, rate > 0 { md += String(format: ", %.0f Mbit/s zum Router", rate) }
        md += " |\n\n"
        if s.speed.count > 1 {
            md += "Verlauf:\n\n| Zeitpunkt | Download | Upload | Latenz |\n|---|---|---|---|\n"
            for h in s.speed.prefix(10) {
                md += "| \(h.date.formatted(date: .abbreviated, time: .shortened)) | " + String(format: "%.1f | %.1f | %.0f ms", h.download, h.upload, h.latency) + " |\n"
            }
            md += "\n"
        }
        return md
    }

    // Updates
    private static func updates(_ s: ReportSnapshot) -> String {
        var md = "## App-Updates\n\n"
        guard let items = s.updates else { return md + "_Nicht geprüft._\n\n" }
        let avail = items.filter { $0.state == .available }
        md += "\(items.count) Apps geprüft, \(avail.count) Updates verfügbar.\n\n"
        md += "| App | Installiert | Neueste | Status | Quelle |\n|---|---|---|---|---|\n"
        let order: [UpdateState] = [.available, .notListed]
        let sorted = items.sorted { a, b in
            let ia = order.firstIndex(of: a.state) ?? 9, ib = order.firstIndex(of: b.state) ?? 9
            return ia == ib ? a.name < b.name : ia < ib
        }
        for i in sorted {
            let status: String = switch i.state {
            case .available: "⬆️ Update verfügbar"
            case .current: "aktuell"
            case .notListed: "nicht mehr im App Store"
            case .selfManaged: "aktualisiert sich selbst"
            case .unknown: "keine Quelle erkannt"
            case .failed(let why): why
            }
            let latest = i.state == .available ? (i.latest ?? "–") : "–"
            md += "| \(cell(i.name)) | \(cell(i.installed)) | \(cell(latest)) | \(status) | \(cell(i.source.label)) |\n"
        }
        return md + "\n"
    }

    // Leistung
    private static func performance(_ s: ReportSnapshot) -> String {
        var md = "## Leistung\n\n"
        guard let checks = s.perfChecks else { return md + "_Nicht geprüft._\n\n" }
        md += "| Bereich | Wert | Bewertung | Hinweis |\n|---|---|---|---|\n"
        for c in checks { md += "| \(cell(c.title)) | \(cell(c.value)) | \(c.status.label) | \(cell(c.advice)) |\n" }
        md += "\n### Größte Verbraucher – Prozessor\n\n_100 % entspricht einem voll ausgelasteten Kern._\n\n| Programm | CPU | Prozesse |\n|---|---|---|\n"
        for g in s.perfCPU { md += "| \(cell(g.name)) | \(String(format: "%.0f %%", g.cpu)) | \(g.processes) |\n" }
        md += "\n### Größte Verbraucher – Arbeitsspeicher\n\n| Programm | Speicher | Prozesse |\n|---|---|---|\n"
        for g in s.perfMemory { md += "| \(cell(g.name)) | \(FileUtils.format(g.memory)) | \(g.processes) |\n" }
        return md + "\n"
    }

    // Cloud
    private static func cloud(_ s: ReportSnapshot) -> String {
        var md = "## Cloud-Speicher (lokal heruntergeladene Dateien)\n\n"
        guard let providers = s.cloud else { return md + "_Nicht geprüft._\n\n" }
        if providers.isEmpty { return md + "Keine Cloud-Dienste gefunden.\n\n" }
        md += "Diese Dateien liegen in der Cloud **und** belegen Platz auf dem Mac. „Download entfernen“ gibt den Platz frei, die Datei bleibt in der Cloud.\n\n"
        for p in providers {
            md += "### \(p.name)\n\n"
            if let err = p.error { md += "_\(err)_\n\n"; continue }
            if let hint = p.mirrorHint {
                md += "Gespiegelt: \(FileUtils.format(p.mirroredSize)) liegen vollständig lokal in `~/\(p.root.lastPathComponent)`. \(hint)\n\n"
                continue
            }
            md += "\(FileUtils.format(p.localSize)) lokal in \(p.items.count) Dateien · \(p.cloudOnlyCount) Dateien nur in der Cloud (\(FileUtils.format(p.cloudOnlySize)))"
            if p.notUploaded > 0 { md += " · \(p.notUploaded) noch nicht hochgeladen" }
            md += "\n\n"
            if p.items.isEmpty { continue }
            // Pfade relativ zum Dienst, damit z. B. keine E-Mail-Adresse aus dem Ordnernamen im Bericht steht
            let rel = p.items.map { item -> CleanItem in
                var c = item
                c = CleanItem(url: URL(fileURLWithPath: "/" + p.name + String(item.url.path.dropFirst(p.root.path.count))),
                              size: item.size, selected: item.selected, date: item.date)
                return c
            }
            md += itemTable(rel, withDate: true).replacingOccurrences(of: "`/" + p.name, with: "`" + p.name)
        }
        return md
    }

    // Große Dateien
    private static func large(_ s: ReportSnapshot) -> String {
        var md = "## Große Dateien\n\n"
        guard let items = s.large else { return md + "_Nicht gesucht._\n\n" }
        let filter = s.largeAge == 0 ? "" : ", unbenutzt seit über \(s.largeAge) Tagen"
        md += "Suche: ab \(s.largeMinMB) MB\(filter) im Benutzerordner (ohne Library). \(items.count) Dateien, \(FileUtils.format(items.reduce(0) { $0 + $1.size })).\n\n"
        if items.isEmpty { return md + "Keine gefunden.\n\n" }
        return md + itemTable(items, withDate: true)
    }

    // Autostart
    private static func startup() -> String {
        var md = "## Autostart und Hintergrunddienste\n\n"
        let items = LaunchScanner.scan()
        if items.isEmpty { return md + "Keine Einträge.\n\n" }
        md += "| Kennung | Bereich | Programm | Signatur | Plist |\n|---|---|---|---|---|\n"
        for i in items {
            let sig = i.program.hasPrefix("/") ? CodeSignature.check(URL(fileURLWithPath: i.program)).text : "–"
            let label = i.label + (i.disabled ? " (deaktiviert)" : "")
            md += "| \(cell(label)) | \(i.scope) | `\(cell(short(i.program)))` | \(sig) | `\(cell(short(i.url.path)))` |\n"
        }
        return md + "\n"
    }

    private static func itemTable(_ items: [CleanItem], withDate: Bool) -> String {
        var md = withDate ? "| Name | Größe | Zuletzt benutzt | Pfad |\n|---|---|---|---|\n" : "| Name | Größe | Pfad |\n|---|---|---|\n"
        for i in items.prefix(maxPerList) {
            let path = "`\(cell(short(i.url.path)))`"
            if withDate {
                let d = i.date.map { $0.formatted(date: .numeric, time: .omitted) } ?? "–"
                md += "| \(cell(i.name)) | \(FileUtils.format(i.size)) | \(d) | \(path) |\n"
            } else {
                md += "| \(cell(i.name)) | \(FileUtils.format(i.size)) | \(path) |\n"
            }
        }
        if items.count > maxPerList {
            let rest = items.dropFirst(maxPerList)
            md += "\n… und \(rest.count) weitere kleinere Einträge (\(FileUtils.format(rest.reduce(0) { $0 + $1.size })))\n"
        }
        return md + "\n"
    }

    private static func short(_ path: String) -> String {
        path.replacingOccurrences(of: FileUtils.home.path, with: "~")
    }

    private static func cell(_ text: String) -> String {
        short(text).replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: "<br>")
    }

    private static func sysctl(_ name: String) -> String {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname(name, &buf, &size, nil, 0)
        return String(cString: buf)
    }
}

// MARK: - Export

@MainActor
enum ReportExporter {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func save(_ text: String) {
        let panel = NSSavePanel()
        let date = Date().formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "Pulito-Bericht-\(date).md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

/// Knopf „Bericht“ für die Kopfzeile einer Ansicht.
struct ReportButton: View {
    let sections: [ReportSection]
    var title = "Bericht"
    /// Läuft vorher, z. B. um einen fehlenden Scan nachzuholen.
    var prepare: (() async -> Void)? = nil

    @State private var busy = false
    @State private var done: String?

    var body: some View {
        Menu {
            Button("Für KI kopieren") { run { ReportExporter.copy($0); flash("Kopiert") } }
            Button("Als Datei sichern …") { run { ReportExporter.save($0) } }
        } label: {
            if busy {
                Label("Erstelle …", systemImage: "hourglass")
            } else if let done {
                Label(done, systemImage: "checkmark")
            } else {
                Label(title, systemImage: "doc.text.magnifyingglass")
            }
        }
        .menuStyle(.button)
        .buttonStyle(GlassButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(busy)
        .help("Bericht als Markdown – zum Einfügen in ChatGPT, Claude & Co., um Dateien erklären zu lassen")
    }

    private func run(_ action: @escaping (String) -> Void) {
        busy = true
        Task {
            await prepare?()
            let text = await Report.build(sections)
            busy = false
            action(text)
        }
    }

    private func flash(_ text: String) {
        done = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            done = nil
        }
    }
}
