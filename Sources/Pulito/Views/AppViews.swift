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
        HSplitView {
            VStack(spacing: 0) {
                TextField("Suchen", text: $search).textFieldStyle(.roundedBorder).padding(8)
                List(filtered, selection: $selection) { app in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 22, height: 22)
                        Text(app.name)
                    }.tag(app)
                }
            }
            .frame(minWidth: 220, idealWidth: 260, maxWidth: 340)

            VStack(spacing: 0) {
                if let app = selection {
                    HStack(spacing: 14) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 56, height: 56)
                        VStack(alignment: .leading) {
                            Text(app.name).font(.title.bold())
                            Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) { confirm = true } label: { Label("Deinstallieren", systemImage: "trash") }
                            .buttonStyle(.borderedProminent).disabled(selectedSize == 0 || loadingFiles)
                    }
                    .padding(20)
                    if isRunning {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text("\(app.name) läuft gerade.")
                            Button("Beenden") {
                                NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
                            }
                        }.padding(.bottom, 8)
                    }
                    if let message { Text(message).font(.callout).padding(8).frame(maxWidth: .infinity).background(.green.opacity(0.15)) }
                    if loadingFiles {
                        Spacer(); ProgressView("Suche zugehörige Dateien …"); Spacer()
                    } else {
                        List {
                            Section("\(files.count) Einträge · \(FileUtils.format(selectedSize)) ausgewählt") {
                                ForEach($files) { $f in FileRow(item: $f) }
                            }
                        }
                    }
                } else {
                    EmptyHint(icon: "app.badge.checkmark", text: "Wähle links eine App")
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task { apps = await Task.detached { AppScanner.installedApps() }.value }
        .onChange(of: selection) { _, app in
            message = nil
            guard let app else { return }
            loadingFiles = true
            Task {
                let f = await Task.detached { AppScanner.files(for: app) }.value
                if selection == app { files = f; loadingFiles = false }
            }
        }
        .confirmationDialog("\(selection?.name ?? "") deinstallieren?", isPresented: $confirm) {
            Button("In den Papierkorb", role: .destructive) { Task { await uninstall() } }
        } message: {
            Text("App und ausgewählte Reste (\(FileUtils.format(selectedSize))) werden in den Papierkorb verschoben.")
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

// MARK: - Autostart

struct StartupView: View {
    @State private var items: [LaunchItem] = []
    @State private var toRemove: LaunchItem?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Autostart", subtitle: "Was beim Anmelden und im Hintergrund startet.") {
                Button { reload() } label: { Label("Aktualisieren", systemImage: "arrow.clockwise") }
                ReportButton(sections: [.startup])
                Button {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                } label: { Label("Anmeldeobjekte …", systemImage: "gearshape") }
            }
            List {
                Section {
                    Text("Apps, die du selbst als Anmeldeobjekt eingestellt hast, verwaltest du in den Systemeinstellungen. Hier siehst du die Hintergrunddienste (LaunchAgents/-Daemons) von Apps. Eigene Benutzer-Agenten kannst du entfernen.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(["Benutzer-Agenten", "System-Agenten", "System-Dienste"], id: \.self) { scope in
                    let group = items.filter { $0.scope == scope }
                    if !group.isEmpty {
                        Section(scope) {
                            ForEach(group) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(item.label).font(.body.weight(.medium))
                                            if item.disabled { Text("deaktiviert").font(.caption).foregroundStyle(.orange) }
                                        }
                                        Text(item.program).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                    }
                                    Spacer()
                                    Button { FileUtils.revealInFinder(item.url) } label: { Image(systemName: "magnifyingglass") }
                                        .buttonStyle(.borderless).help("Im Finder zeigen")
                                    if item.isUser {
                                        Button { toRemove = item } label: { Image(systemName: "trash") }
                                            .buttonStyle(.borderless).help("Entfernen")
                                    }
                                }
                            }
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
