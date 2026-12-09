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
    var allGood: Bool { store.threatCount == 0 && store.problemChecks == 0 }

    var body: some View {
        ResultPage {
            PageHeader(title: "Schutz", subtitle: subtitle) {
                Button { Task { await store.scan() } } label: { Label("Erneut scannen", systemImage: "arrow.clockwise") }
                    .disabled(store.isScanning)
                ReportButton(sections: [.protection]).disabled(store.isScanning)
            }
        } content: {
            if let m = store.message { MessageBanner(text: m) }
            if store.isScanning {
                ProgressView("Prüfe \(store.progress)").frame(maxWidth: .infinity).padding(40)
            } else {
                // Großes Ergebnis oben
                HStack(spacing: 16) {
                    Image(systemName: allGood ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 40)).foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                        .background(LinearGradient(colors: allGood ? [Color(hex: 0x5BE39B), Color(hex: 0x1B8F5A)] : [Color(hex: 0xFFB35C), Color(hex: 0xC0392B)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(allGood ? "Dein Mac ist geschützt" : "Ein paar Punkte solltest du ansehen")
                            .font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                        Text("\(store.checks.filter(\.ok).count) von \(store.checks.count) Schutzfunktionen aktiv · \(store.threatCount) Funde")
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Spacer()
                }
                .glassCard()

                GlassSection(title: "Sicherheitseinstellungen", icon: "lock.shield") {
                    ForEach(Array(store.checks.enumerated()), id: \.element.id) { i, check in
                        CheckRow(check: check)
                        if i < store.checks.count - 1 { RowDivider() }
                    }
                }

                GlassSection(title: "Funde", icon: "magnifyingglass") {
                    if infoCount > 0 {
                        Toggle("\(infoCount) Hinweise zeigen", isOn: $showInfos).toggleStyle(.checkbox)
                            .font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                } content: {
                    if visibleFindings.isEmpty {
                        Label("Keine Bedrohungen oder verdächtigen Einträge gefunden.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color(hex: 0x7CF0AE)).padding(.vertical, 8)
                    }
                    ForEach(visibleFindings) { f in
                        FindingRow(finding: f) { toRemove = f }
                        RowDivider()
                    }
                }

                Text("Pulito erkennt bekannte Adware-Familien, verdächtige Hintergrunddienste und veränderte Apps. Einen vollwertigen Virenscanner mit ständig aktualisierter Datenbank ersetzt das nicht – den Grundschutz übernimmt Apples XProtect, das oben mitgeprüft wird.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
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
        guard let d = store.lastScan, !store.isScanning else { return "" }
        let t = store.threatCount, c = store.problemChecks
        let state = t == 0 && c == 0 ? "Alles in Ordnung" : "\(t) Funde, \(c) Einstellungen prüfen"
        return "\(state) · zuletzt \(d.formatted(date: .omitted, time: .shortened))"
    }
}

private struct CheckRow: View {
    let check: SecurityCheck
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: check.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(check.ok ? Color(hex: 0x7CF0AE) : Color(hex: 0xFFC46B)).font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(check.title).font(.body.weight(.medium)).foregroundStyle(.white)
                Text(check.detail).font(.caption).foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
            if !check.ok, let s = check.settingsURL, let url = URL(string: s) {
                Button("Einstellungen …") { NSWorkspace.shared.open(url) }.buttonStyle(GlassButtonStyle())
            }
        }
        .padding(.vertical, 8)
    }
}

private struct FindingRow: View {
    let finding: Finding
    let onRemove: () -> Void

    var color: Color {
        switch finding.severity {
        case .danger: Color(hex: 0xFF6B6B)
        case .warning: Color(hex: 0xFFC46B)
        case .info: .white.opacity(0.6)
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
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(finding.title).font(.body.weight(.medium)).foregroundStyle(.white).lineLimit(1).truncationMode(.middle)
                    Text(finding.severity.label).font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 1)
                        .background(color.opacity(0.22), in: Capsule()).foregroundStyle(color)
                }
                Text(finding.detail).font(.caption).foregroundStyle(.white.opacity(0.65)).textSelection(.enabled)
            }
            Spacer()
            if let url = finding.url {
                Button { FileUtils.revealInFinder(url) } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless).foregroundStyle(.white.opacity(0.7)).help("Im Finder zeigen")
                if finding.severity >= .warning || finding.launchLabel != nil {
                    Button("Entfernen", action: onRemove).buttonStyle(GlassButtonStyle())
                }
            } else {
                Button("Geräteverwaltung …") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Profiles-Settings.extension")!)
                }
                .buttonStyle(GlassButtonStyle())
            }
        }
        .padding(.vertical, 8)
    }
}
