import AppKit
import SwiftUI

struct UpdatesView: View {
    let store = AppUpdatesStore.shared
    @State private var showCurrent = false
    @State private var showOther = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Updates", subtitle: subtitle) {
                Button { Task { await store.check() } } label: {
                    Label(store.lastCheck == nil ? "Nach Updates suchen" : "Erneut suchen", systemImage: "arrow.down.app")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isChecking)
                ReportButton(sections: [.updates]) { if store.lastCheck == nil { await store.check() } }
                    .disabled(store.isChecking)
            }
            if let m = store.message {
                Text(m).font(.callout).padding(8).frame(maxWidth: .infinity).background(.green.opacity(0.15))
            }
            if store.isChecking {
                ProgressView("Suche Updates für deine Apps …").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.lastCheck == nil {
                VStack(spacing: 12) {
                    Image(systemName: "arrow.down.app").font(.system(size: 48)).foregroundStyle(.secondary)
                    Text("App-Updater").font(.title2.bold())
                    Text("Prüft deine Apps auf neue Versionen – über den App Store, die Update-Feeds der Hersteller, GitHub-Releases und Homebrew.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 460)
                    Text("Dafür fragt Pulito bei Apple und den Update-Servern der Hersteller nach, welche Version aktuell ist – genau wie die Apps es selbst tun. Persönliche Daten werden nicht gesendet.")
                        .font(.caption).multilineTextAlignment(.center).foregroundStyle(.tertiary).frame(maxWidth: 460)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    Section {
                        if store.available.isEmpty {
                            Label("Alle erkannten Apps sind aktuell.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                        ForEach(store.available) { item in
                            UpdateRow(item: item, busy: store.busy == item.url) { Task { await store.update(item) } }
                        }
                    } header: {
                        HStack {
                            Text("Updates verfügbar (\(store.available.count))")
                            Spacer()
                            if store.available.contains(where: { if case .appStore = $0.source { true } else { false } }) {
                                Button("App Store öffnen") {
                                    NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!)
                                }
                                .buttonStyle(.borderless).font(.caption)
                            }
                        }
                    }
                    Section(isExpanded: $showCurrent) {
                        ForEach(store.current) { UpdateRow(item: $0, busy: false, onUpdate: nil) }
                    } header: {
                        Text("Aktuell (\(store.current.count))")
                    }
                    Section(isExpanded: $showOther) {
                        ForEach(store.other) { UpdateRow(item: $0, busy: false, onUpdate: nil) }
                    } header: {
                        Text("Nicht prüfbar oder selbst aktualisierend (\(store.other.count))")
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    private var subtitle: String {
        guard let d = store.lastCheck, !store.isChecking else { return "Neue Versionen deiner Apps finden." }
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
        case .available: "\(item.installed) → \(item.latest ?? "?")"
        case .current: "\(item.installed) ist aktuell"
        case .notListed: "\(item.installed) · im App Store nicht mehr erhältlich (evtl. durch neue App ersetzt)"
        case .selfManaged: "\(item.installed) · \(item.source.label)"
        case .unknown: "\(item.installed) · keine Update-Quelle erkannt"
        case .failed(let why): "\(item.installed) · \(why)"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.body.weight(.medium))
                Text(statusText).font(.caption).foregroundStyle(item.state == .available ? Color.accentColor : .secondary)
                if item.state == .available {
                    Text("über \(item.source.label)").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            if busy {
                ProgressView().controlSize(.small)
            } else if let onUpdate {
                Button(buttonTitle, action: onUpdate)
            } else if item.state == .notListed, let url = item.storeURL {
                Button("Im App Store") { NSWorkspace.shared.open(url) }.controlSize(.small)
            }
        }
        .padding(.vertical, 2)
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
