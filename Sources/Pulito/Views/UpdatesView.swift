import AppKit
import SwiftUI

struct UpdatesView: View {
    let store = AppUpdatesStore.shared
    @State private var showCurrent = false
    @State private var showOther = false

    var storeUpdates: Int {
        store.available.filter { if case .appStore = $0.source { true } else { false } }.count
    }

    var body: some View {
        ResultPage {
            PageHeader(title: "Updates", subtitle: subtitle) {
                Button { Task { await store.check() } } label: { Label("Erneut suchen", systemImage: "arrow.clockwise") }
                    .disabled(store.isChecking)
                ReportButton(sections: [.updates]).disabled(store.isChecking)
            }
        } content: {
            if let m = store.message { MessageBanner(text: m) }
            if store.isChecking {
                ProgressView("Suche Updates für deine Apps …").frame(maxWidth: .infinity).padding(40)
            } else {
                GlassSection(title: "Updates verfügbar (\(store.available.count))", icon: "arrow.down.circle") {
                    if store.available.isEmpty {
                        Label("Alle erkannten Apps sind aktuell.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color(hex: 0x7CF0AE)).padding(.vertical, 8)
                    }
                    ForEach(store.available) { item in
                        UpdateRow(item: item, busy: store.busy == item.url) { Task { await store.update(item) } }
                        RowDivider()
                    }
                }
                collapsible("Aktuell", count: store.current.count, open: $showCurrent) {
                    ForEach(store.current) { UpdateRow(item: $0, busy: false, onUpdate: nil); RowDivider() }
                }
                collapsible("Nicht prüfbar oder selbst aktualisierend", count: store.other.count, open: $showOther) {
                    ForEach(store.other) { UpdateRow(item: $0, busy: false, onUpdate: nil); RowDivider() }
                }
                Text("Pulito fragt bei Apple und den Update-Servern der Hersteller nach, welche Version aktuell ist – genau wie die Apps es selbst tun. Persönliche Daten werden nicht gesendet.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        } dock: {
            if storeUpdates > 0 {
                ActionDock(item: .updates, title: "App Store",
                           caption: "\(storeUpdates) Update\(storeUpdates == 1 ? "" : "s") im App Store installieren",
                           enabled: true) {
                    NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!)
                }
            }
        }
    }

    private func collapsible<Content: View>(_ title: String, count: Int, open: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        GlassSection(title: "\(title) (\(count))", icon: open.wrappedValue ? "chevron.down" : "chevron.right") {
            Button(open.wrappedValue ? "Ausblenden" : "Anzeigen") {
                withAnimation(.easeInOut(duration: 0.2)) { open.wrappedValue.toggle() }
            }
            .buttonStyle(GlassButtonStyle())
        } content: {
            if open.wrappedValue { content() }
        }
    }

    private var subtitle: String {
        guard let d = store.lastCheck, !store.isChecking else { return "" }
        let n = store.available.count
        return (n == 0 ? "Alles aktuell" : "\(n) Update\(n == 1 ? "" : "s") verfügbar") + " · \(store.items.count) Apps geprüft · \(d.formatted(date: .omitted, time: .shortened))"
    }
}

private struct UpdateRow: View {
    let item: AppUpdateItem
    let busy: Bool
    let onUpdate: (() -> Void)?

    var statusText: String {
        switch item.state {
        case .available: "\(item.installed)  →  \(item.latest ?? "?")"
        case .current: "\(item.installed) ist aktuell"
        case .notListed: "\(item.installed) · im App Store nicht mehr erhältlich (evtl. durch neue App ersetzt)"
        case .selfManaged: "\(item.installed) · \(item.source.label)"
        case .unknown: "\(item.installed) · keine Update-Quelle erkannt"
        case .failed(let why): "\(item.installed) · \(why)"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.body.weight(.medium)).foregroundStyle(.white)
                Text(statusText).font(.caption)
                    .foregroundStyle(item.state == .available ? Color(hex: 0x9FD0FF) : .white.opacity(0.6))
                if item.state == .available {
                    Text("über \(item.source.label)").font(.caption2).foregroundStyle(.white.opacity(0.45))
                }
            }
            Spacer()
            if busy {
                ProgressView().controlSize(.small)
            } else if let onUpdate {
                Button(buttonTitle, action: onUpdate).buttonStyle(GlassButtonStyle())
            } else if item.state == .notListed, let url = item.storeURL {
                Button("Im App Store") { NSWorkspace.shared.open(url) }.buttonStyle(GlassButtonStyle())
            }
        }
        .padding(.vertical, 7)
    }

    var buttonTitle: String {
        switch item.source {
        case .appStore: "Im App Store"
        case .homebrew: "Aktualisieren"
        case .sparkle: "App öffnen"
        default: item.downloadURL != nil ? "Download-Seite" : "App öffnen"
        }
    }
}
