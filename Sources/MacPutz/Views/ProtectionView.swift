import AppKit
import SwiftUI

struct ProtectionView: View {
    let store = ProtectionStore.shared
    @State private var toRemove: Finding?
    @State private var showInfos = false

    var visibleFindings: [Finding] {
        showInfos ? store.findings : store.findings.filter { $0.severity >= .warning }
    }
    var infoCount: Int { store.findings.filter { $0.severity == .info }.count }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Schutz", subtitle: subtitle) {
                Button { Task { await store.scan() } } label: {
                    Label(store.lastScan == nil ? "Scan starten" : "Erneut scannen", systemImage: "shield.lefthalf.filled")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isScanning)
                ReportButton(sections: [.protection]) { if store.lastScan == nil { await store.scan() } }
                    .disabled(store.isScanning)
            }
            if let m = store.message {
                Text(m).font(.callout).padding(8).frame(maxWidth: .infinity).background(.green.opacity(0.15))
            }
            if store.isScanning {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Prüfe \(store.progress)").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.lastScan == nil {
                VStack(spacing: 12) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 48)).foregroundStyle(.secondary)
                    Text("Schutzscan").font(.title2.bold())
                    Text("Prüft die Sicherheitseinstellungen deines Mac, Hintergrunddienste, installierte Apps und Library-Ordner auf bekannte Adware, verdächtige Orte und ungültige Signaturen.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 460)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    Section("Sicherheitseinstellungen") {
                        ForEach(store.checks) { check in CheckRow(check: check) }
                    }
                    Section {
                        if visibleFindings.isEmpty {
                            Label("Keine Bedrohungen oder verdächtigen Einträge gefunden.", systemImage: "checkmark.shield.fill")
                                .foregroundStyle(.green).padding(.vertical, 6)
                        }
                        ForEach(visibleFindings) { f in
                            FindingRow(finding: f) { toRemove = f }
                        }
                    } header: {
                        HStack {
                            Text("Funde")
                            Spacer()
                            if infoCount > 0 {
                                Toggle("\(infoCount) Hinweise zeigen", isOn: $showInfos).toggleStyle(.checkbox).font(.caption)
                            }
                        }
                    }
                    Section {
                        Text("MacPutz erkennt bekannte Adware-Familien, verdächtige Hintergrunddienste und veränderte Apps. Einen vollwertigen Virenscanner mit ständig aktualisierter Datenbank ersetzt das nicht – den Grundschutz übernimmt Apples XProtect, das oben mitgeprüft wird.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .confirmationDialog("„\(toRemove?.title ?? "")“ entfernen?",
                            isPresented: Binding(get: { toRemove != nil }, set: { if !$0 { toRemove = nil } })) {
            Button("In den Papierkorb", role: .destructive) {
                guard let f = toRemove else { return }
                Task { await store.remove(f) }
            }
        } message: {
            if let f = toRemove {
                Text(([f.url].compactMap { $0 } + f.extra).map { $0.path.replacingOccurrences(of: FileUtils.home.path, with: "~") }.joined(separator: "\n"))
            }
        }
    }

    private var subtitle: String {
        guard let d = store.lastScan, !store.isScanning else { return "Sicherheit prüfen und Schadsoftware finden." }
        let t = store.threatCount, c = store.problemChecks
        let state = t == 0 && c == 0 ? "Alles in Ordnung" : "\(t) Funde, \(c) Einstellungen prüfen"
        return "\(state) · zuletzt \(d.formatted(date: .omitted, time: .shortened))"
    }
}

private struct CheckRow: View {
    let check: SecurityCheck
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: check.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(check.ok ? .green : .orange).font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(check.title).font(.body.weight(.medium))
                Text(check.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !check.ok, let s = check.settingsURL, let url = URL(string: s) {
                Button("Einstellungen …") { NSWorkspace.shared.open(url) }
            }
        }
        .padding(.vertical, 3)
    }
}

private struct FindingRow: View {
    let finding: Finding
    let onRemove: () -> Void

    var color: Color {
        switch finding.severity {
        case .danger: .red
        case .warning: .orange
        case .info: .secondary
        }
    }
    var icon: String {
        switch finding.severity {
        case .danger: "xmark.shield.fill"
        case .warning: "exclamationmark.shield.fill"
        case .info: "info.circle"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(color).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(finding.title).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    Text(finding.severity.label).font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 1)
                        .background(color.opacity(0.18), in: Capsule()).foregroundStyle(color)
                }
                Text(finding.detail).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Spacer()
            if let url = finding.url {
                Button { FileUtils.revealInFinder(url) } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless).help("Im Finder zeigen")
                if finding.severity >= .warning || finding.launchLabel != nil {
                    Button("Entfernen", role: .destructive, action: onRemove)
                }
            } else {
                Button("Geräteverwaltung …") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Profiles-Settings.extension")!)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
