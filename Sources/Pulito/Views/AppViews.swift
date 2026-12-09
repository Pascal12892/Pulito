import AppKit
import SwiftUI

// MARK: - Deinstallieren

struct UninstallView: View {
    @State private var apps: [InstalledApp] = []
    @State private var selection: InstalledApp?
    @State private var files: [CleanItem] = []
    @State private var loadingFiles = false
    @State private var search = ""
    @State private var confirm = false
    @State private var message: String?

    var filtered: [InstalledApp] {
        search.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }
    var selectedSize: Int64 { files.filter(\.selected).reduce(0) { $0 + $1.size } }
    var isRunning: Bool {
        guard let s = selection else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: s.bundleID).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Deinstallieren", subtitle: "\(apps.count) Apps · Apple-Apps werden nicht angezeigt") { EmptyView() }
            HStack(alignment: .top, spacing: 16) {
                // App-Liste
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
                        TextField("App suchen", text: $search).textFieldStyle(.plain).foregroundStyle(.white)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(filtered) { app in
                                AppListRow(app: app, selected: app == selection) { select(app) }
                            }
                        }
                    }
                }
                .padding(12)
                .frame(width: 270)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
                .padding(.bottom, 20)

                // Details
                ZStack(alignment: .bottom) {
                    if let app = selection {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(spacing: 16) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 72, height: 72)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(app.name).font(.system(size: 26, weight: .semibold)).foregroundStyle(.white)
                                        Text(app.bundleID).font(.caption).foregroundStyle(.white.opacity(0.6))
                                    }
                                    Spacer()
                                }
                                .glassCard()
                                if isRunning {
                                    HStack {
                                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: 0xFFC46B))
                                        Text("\(app.name) läuft gerade.").foregroundStyle(.white)
                                        Spacer()
                                        Button("Beenden") {
                                            NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
                                        }
                                        .buttonStyle(GlassButtonStyle())
                                    }
                                    .glassCard()
                                }
                                if let message { MessageBanner(text: message) }
                                if loadingFiles {
                                    ProgressView("Suche zugehörige Dateien …").frame(maxWidth: .infinity).padding(30)
                                } else {
                                    GlassSection(title: "App und Reste · \(files.count) Einträge", icon: "folder") {
                                        ForEach($files) { $f in FileRow(item: $f); RowDivider() }
                                    }
                                }
                            }
                            .padding(.bottom, 170)
                        }
                    } else {
                        VStack(spacing: 14) {
                            GlassEmblem(symbol: "xmark.app", theme: .of(.uninstall), size: 150)
                                .frame(width: 200, height: 200)
                            Text("Wähle links eine App").font(.title3.weight(.semibold)).foregroundStyle(.white)
                            Text("Pulito findet dazu Einstellungen, Caches und Container in deiner Library.")
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if selection != nil {
                        ActionDock(item: .uninstall, title: "Deinstal-\nlieren",
                                   caption: selectedSize > 0 ? "\(FileUtils.format(selectedSize)) in den Papierkorb" : "Nichts ausgewählt",
                                   enabled: selectedSize > 0 && !loadingFiles) { confirm = true }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 28)
        }
        .task { apps = await Task.detached { AppScanner.installedApps() }.value }
        .confirmationDialog("\(selection?.name ?? "") deinstallieren?", isPresented: $confirm) {
            Button("In den Papierkorb", role: .destructive) { Task { await uninstall() } }
        } message: {
            Text("App und ausgewählte Reste (\(FileUtils.format(selectedSize))) werden in den Papierkorb verschoben.")
        }
    }

    private func select(_ app: InstalledApp) {
        selection = app
        message = nil
        loadingFiles = true
        Task {
            let f = await Task.detached { AppScanner.files(for: app) }.value
            if selection == app { files = f; loadingFiles = false }
        }
    }

    private func uninstall() async {
        guard let app = selection else { return }
        let r = await FileUtils.moveToTrash(files.filter(\.selected).map(\.url))
        message = r.failed.isEmpty ? "\(app.name) wurde entfernt." : "\(r.moved) entfernt, \(r.failed.count) fehlgeschlagen."
        if !FileManager.default.fileExists(atPath: app.url.path) {
            apps.removeAll { $0 == app }
            selection = nil
            files = []
        } else {
            files = await Task.detached { AppScanner.files(for: app) }.value
        }
    }
}

private struct AppListRow: View {
    let app: InstalledApp
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 26, height: 26)
                Text(app.name).foregroundStyle(.white).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(.white.opacity(selected ? 0.2 : hover ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Autostart

struct StartupView: View {
    @State private var items: [LaunchItem] = []
    @State private var toRemove: LaunchItem?

    var body: some View {
        ResultPage {
            PageHeader(title: "Autostart", subtitle: "\(items.count) Hintergrunddienste von Apps") {
                Button { reload() } label: { Label("Aktualisieren", systemImage: "arrow.clockwise") }
                ReportButton(sections: [.startup])
                Button {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                } label: { Label("Anmeldeobjekte …", systemImage: "gearshape") }
            }
        } content: {
            Text("Apps, die du selbst als Anmeldeobjekt eingestellt hast, verwaltest du in den Systemeinstellungen. Hier siehst du die Hintergrunddienste (LaunchAgents/-Daemons) von Apps. Eigene Benutzer-Agenten kannst du entfernen.")
                .font(.callout).foregroundStyle(.white.opacity(0.7))
            ForEach(["Benutzer-Agenten", "System-Agenten", "System-Dienste"], id: \.self) { scope in
                let group = items.filter { $0.scope == scope }
                if !group.isEmpty {
                    GlassSection(title: "\(scope) (\(group.count))", icon: scope == "Benutzer-Agenten" ? "person" : "gearshape.2") {
                        ForEach(group) { item in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(item.label).font(.body.weight(.medium)).foregroundStyle(.white)
                                        if item.disabled {
                                            Text("deaktiviert").font(.caption2.bold()).foregroundStyle(Color(hex: 0xFFC46B))
                                        }
                                    }
                                    Text(item.program).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.middle)
                                }
                                Spacer()
                                Button { FileUtils.revealInFinder(item.url) } label: { Image(systemName: "magnifyingglass") }
                                    .buttonStyle(.borderless).foregroundStyle(.white.opacity(0.7)).help("Im Finder zeigen")
                                if item.isUser {
                                    Button("Entfernen") { toRemove = item }.buttonStyle(GlassButtonStyle())
                                }
                            }
                            .padding(.vertical, 7)
                            RowDivider()
                        }
                    }
                }
            }
        }
        .onAppear(perform: reload)
        .confirmationDialog("„\(toRemove?.label ?? "")“ entfernen?", isPresented: Binding(get: { toRemove != nil }, set: { if !$0 { toRemove = nil } })) {
            Button("In den Papierkorb", role: .destructive) {
                guard let item = toRemove else { return }
                Task { _ = await FileUtils.moveToTrash([item.url]); reload() }
            }
        } message: {
            Text("Wirkt ab dem nächsten Anmelden. Die zugehörige App kann den Dienst beim nächsten Start neu anlegen.")
        }
    }

    private func reload() { items = LaunchScanner.scan() }
}
