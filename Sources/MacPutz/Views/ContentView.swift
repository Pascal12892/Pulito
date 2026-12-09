import SwiftUI

struct ContentView: View {
    @Bindable var nav = Navigation.shared

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $nav.selection) { item in
                Label(item.rawValue, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            switch nav.selection ?? .overview {
            case .overview: OverviewView()
            case .junk: JunkView()
            case .protection: ProtectionView()
            case .large: LargeFilesView()
            case .uninstall: UninstallView()
            case .startup: StartupView()
            }
        }
        .frame(minWidth: 860, minHeight: 560)
    }
}

// MARK: - Übersicht

struct OverviewView: View {
    let monitor = SystemMonitor.shared
    let junk = JunkStore.shared
    let protection = ProtectionStore.shared
    @State private var folders: [(String, Int64)] = []
    @State private var loadingFolders = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Übersicht", subtitle: "So geht es deinem Mac gerade.") { EmptyView() }

                GroupBox {
                    VStack(spacing: 14) {
                        StatBar(title: "Festplatte", icon: "internaldrive", fraction: monitor.diskUsedFraction,
                                detail: "\(FileUtils.format(monitor.diskFree)) frei von \(FileUtils.format(monitor.diskTotal))")
                        StatBar(title: "Arbeitsspeicher", icon: "memorychip", fraction: monitor.memFraction,
                                detail: "\(FileUtils.format(Int64(monitor.memUsed))) von \(FileUtils.format(Int64(monitor.memTotal)))")
                        StatBar(title: "Prozessor", icon: "cpu", fraction: monitor.cpu,
                                detail: "\(Int(monitor.cpu * 100)) %")
                        if let b = monitor.battery {
                            StatBar(title: monitor.charging ? "Akku (lädt)" : "Akku",
                                    icon: monitor.charging ? "battery.100.bolt" : "battery.75",
                                    fraction: Double(b) / 100, detail: "\(b) %")
                        }
                    }
                    .padding(8)
                }
                .padding(.horizontal, 24)

                HStack(spacing: 14) {
                    tile("Systemmüll", "trash", junk.hasScanned ? FileUtils.format(junk.total) : "Noch nicht geprüft", .junk)
                    tile("Schutz", "shield.lefthalf.filled", protectionText, .protection)
                    tile("Große Dateien", "doc.badge.ellipsis", "Platzfresser finden", .large)
                    tile("Deinstallieren", "app.badge.checkmark", "Apps restlos entfernen", .uninstall)
                }
                .padding(.horizontal, 24)

                GroupBox("Was belegt deinen Benutzerordner?") {
                    if loadingFolders {
                        ProgressView("Ordner werden gemessen …").frame(maxWidth: .infinity).padding()
                    } else if folders.isEmpty {
                        Button("Ordnergrößen messen") { Task { await loadFolders() } }.padding()
                    } else {
                        let maxSize = folders.first?.1 ?? 1
                        VStack(spacing: 8) {
                            ForEach(folders, id: \.0) { name, size in
                                HStack {
                                    Text(name).frame(width: 140, alignment: .leading)
                                    GeometryReader { g in
                                        RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.7))
                                            .frame(width: max(2, g.size.width * Double(size) / Double(maxSize)))
                                    }
                                    .frame(height: 10)
                                    Text(FileUtils.format(size)).monospacedDigit().frame(width: 80, alignment: .trailing)
                                }
                            }
                        }
                        .padding(8)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
    }

    private var protectionText: String {
        guard protection.lastScan != nil else { return "Noch nicht geprüft" }
        let n = protection.threatCount + protection.problemChecks
        return n == 0 ? "Alles in Ordnung" : "\(n) Punkte prüfen"
    }

    private func tile(_ title: String, _ icon: String, _ text: String, _ target: SidebarItem) -> some View {
        Button { Navigation.shared.selection = target } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor)
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func loadFolders() async {
        loadingFolders = true
        folders = await Task.detached {
            FileUtils.children(of: FileUtils.home)
                .filter { !$0.lastPathComponent.hasPrefix(".") && (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
                .map { ($0.lastPathComponent, FileUtils.allocatedSize(of: $0)) }
                .filter { $0.1 > 0 }
                .sorted { $0.1 > $1.1 }
                .prefix(12)
                .map { $0 }
        }.value
        loadingFolders = false
    }
}

// MARK: - Systemmüll

struct JunkView: View {
    @Bindable var store = JunkStore.shared
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Systemmüll",
                       subtitle: store.hasScanned ? "\(FileUtils.format(store.total)) gefunden, \(FileUtils.format(store.selectedSize)) ausgewählt"
                                                  : "Caches, Logs und Entwickler-Reste finden.") {
                Button { Task { await store.scan() } } label: { Label("Prüfen", systemImage: "magnifyingglass") }
                    .disabled(store.isScanning || store.isCleaning)
                Button { confirm = true } label: { Label("Aufräumen", systemImage: "sparkles") }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedSize == 0 || store.isScanning || store.isCleaning)
            }
            if let m = store.message {
                Text(m).font(.callout).padding(8).frame(maxWidth: .infinity)
                    .background(.green.opacity(0.15))
            }
            if store.isScanning || store.isCleaning {
                Spacer()
                ProgressView(store.isCleaning ? "Wird in den Papierkorb verschoben …" : "Wird geprüft …")
                Spacer()
            } else if !store.hasScanned {
                EmptyHint(icon: "trash", text: "Klicke auf „Prüfen“")
            } else {
                List {
                    ForEach($store.categories) { $cat in
                        if !cat.items.isEmpty {
                        DisclosureGroup {
                            ForEach($cat.items) { $item in FileRow(item: $item) }
                        } label: {
                            HStack {
                                Toggle("", isOn: Binding(
                                    get: { !cat.items.isEmpty && cat.items.allSatisfy(\.selected) },
                                    set: { v in for i in cat.items.indices { cat.items[i].selected = v } }
                                )).labelsHidden().disabled(cat.items.isEmpty)
                                Image(systemName: cat.icon).frame(width: 22).foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading) {
                                    Text(cat.title).font(.headline)
                                    Text(cat.detail).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(FileUtils.format(cat.total)).monospacedDigit().font(.headline)
                            }
                            .padding(.vertical, 4)
                        }
                        }
                    }
                }
            }
        }
        .confirmationDialog("\(FileUtils.format(store.selectedSize)) in den Papierkorb verschieben?", isPresented: $confirm) {
            Button("In den Papierkorb") { Task { await store.clean() } }
        } message: {
            Text("Die Dateien landen im Papierkorb. Du kannst sie von dort zurücklegen, bis du ihn leerst.")
        }
    }
}

// MARK: - Große Dateien

struct LargeFilesView: View {
    @State private var items: [CleanItem] = []
    @State private var minMB = 500
    @State private var age = 0
    @State private var scanning = false
    @State private var scanned = false
    @State private var confirm = false
    @State private var message: String?

    var selectedSize: Int64 { items.filter(\.selected).reduce(0) { $0 + $1.size } }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Große Dateien", subtitle: scanned ? "\(items.count) Dateien, \(FileUtils.format(items.reduce(0) { $0 + $1.size }))" : "Platzfresser in deinem Benutzerordner.") {
                Picker("Ab", selection: $minMB) {
                    Text("100 MB").tag(100); Text("500 MB").tag(500); Text("1 GB").tag(1000); Text("5 GB").tag(5000)
                }.frame(width: 120)
                Picker("Unbenutzt", selection: $age) {
                    Text("egal").tag(0); Text("> 3 Monate").tag(90); Text("> 1 Jahr").tag(365)
                }.frame(width: 170)
                Button { Task { await scan() } } label: { Label("Suchen", systemImage: "magnifyingglass") }
                    .disabled(scanning)
                Button { confirm = true } label: { Label("Entfernen", systemImage: "trash") }
                    .buttonStyle(.borderedProminent).disabled(selectedSize == 0)
            }
            if let message { Text(message).font(.callout).padding(8).frame(maxWidth: .infinity).background(.green.opacity(0.15)) }
            if scanning {
                Spacer(); ProgressView("Benutzerordner wird durchsucht …"); Spacer()
            } else if !scanned {
                EmptyHint(icon: "doc.badge.ellipsis", text: "Klicke auf „Suchen“")
            } else if items.isEmpty {
                EmptyHint(icon: "checkmark.circle", text: "Keine Dateien gefunden")
            } else {
                List($items) { $item in FileRow(item: $item) }
            }
        }
        .confirmationDialog("\(FileUtils.format(selectedSize)) in den Papierkorb verschieben?", isPresented: $confirm) {
            Button("In den Papierkorb") { Task { await remove() } }
        }
    }

    private func scan() async {
        scanning = true; message = nil
        let min = Int64(minMB) * 1_000_000, days = age == 0 ? nil : age
        items = await Task.detached { LargeFileScanner.scan(minSize: min, olderThanDays: days) }.value
        scanning = false; scanned = true
    }

    private func remove() async {
        let sel = items.filter(\.selected).map(\.url)
        let r = await FileUtils.moveToTrash(sel)
        message = "\(r.moved) Dateien in den Papierkorb verschoben" + (r.failed.isEmpty ? "." : ", \(r.failed.count) fehlgeschlagen.")
        items.removeAll { $0.selected && !r.failed.contains($0.url) }
    }
}
