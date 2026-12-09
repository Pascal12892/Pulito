import SwiftUI

// MARK: - Fenster

struct ContentView: View {
    @Bindable var nav = Navigation.shared

    var body: some View {
        let item = nav.selection ?? .overview
        HStack(spacing: 0) {
            Sidebar(selection: item) { nav.selection = $0 }
                .frame(width: 236)
            ModuleHost(item: item)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(item)
                .transition(.opacity)
        }
        .background {
            ZStack {
                ThemeBackground(theme: .of(item)).id(item).transition(.opacity)
            }
            .ignoresSafeArea()
        }
        .animation(.easeInOut(duration: 0.45), value: item)
        .environment(\.colorScheme, .dark)
        .scrollContentBackground(.hidden)
        .tint(ModuleTheme.of(item).glow)
        .frame(minWidth: 1000, minHeight: 660)
    }
}

// MARK: - Seitenleiste

struct Sidebar: View {
    let selection: SidebarItem
    let select: (SidebarItem) -> Void
    let monitor = SystemMonitor.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text("Pulito").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
            }
            .padding(.leading, 14)
            .padding(.top, 46)
            .padding(.bottom, 26)

            ForEach(SidebarItem.allCases) { item in
                SidebarRow(item: item, selected: item == selection, badge: badge(for: item)) { select(item) }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                MiniBar(label: "CPU", value: monitor.cpu, text: "\(Int(monitor.cpu * 100)) %")
                MiniBar(label: "RAM", value: monitor.memFraction, text: FileUtils.format(Int64(monitor.memUsed)))
                MiniBar(label: "SSD", value: monitor.diskUsedFraction, text: "\(FileUtils.format(monitor.diskFree)) frei")
            }
            .padding(12)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.black.opacity(0.12))
    }

    /// Kleine Zahl rechts neben dem Eintrag, sobald ein Scan etwas gefunden hat.
    private func badge(for item: SidebarItem) -> String? {
        switch item {
        case .junk: JunkStore.shared.hasScanned && JunkStore.shared.total > 0 ? FileUtils.format(JunkStore.shared.total) : nil
        case .updates: AppUpdatesStore.shared.available.isEmpty ? nil : "\(AppUpdatesStore.shared.available.count)"
        case .protection: ProtectionStore.shared.threatCount > 0 ? "\(ProtectionStore.shared.threatCount)" : nil
        default: nil
        }
    }
}

private struct SidebarRow: View {
    let item: SidebarItem
    let selected: Bool
    let badge: String?
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        let theme = ModuleTheme.of(item)
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: item.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(
                        LinearGradient(colors: [theme.glow.opacity(selected ? 0.95 : 0.55), theme.base.opacity(selected ? 1 : 0.6)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(item.rawValue)
                    .font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .foregroundStyle(.white.opacity(selected ? 1 : 0.85))
                Spacer()
                if let badge {
                    Text(badge).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.16))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.2)))
                } else if hover {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.07))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

private struct MiniBar: View {
    let label: String
    let value: Double
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(text).font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.85))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(.white.opacity(0.8)).frame(width: max(3, g.size.width * min(max(value, 0), 1)))
                }
            }
            .frame(height: 4)
        }
    }
}

// MARK: - Bereich: Startseite oder Ergebnisse

struct ModuleHost: View {
    let item: SidebarItem

    var body: some View {
        if hasResults {
            results.transition(.opacity)
        } else {
            HeroView(item: item, busy: busy, progress: progress) { start() }
        }
    }

    private var hasResults: Bool {
        switch item {
        case .overview: CheckupStore.shared.lastRun != nil
        case .junk: JunkStore.shared.hasScanned
        case .protection: ProtectionStore.shared.lastScan != nil
        case .performance: PerformanceStore.shared.lastScan != nil
        case .speed: SpeedStore.shared.last != nil
        case .updates: AppUpdatesStore.shared.lastCheck != nil
        case .large: LargeFilesStore.shared.hasScanned
        case .cloud: CloudStore.shared.hasScanned
        case .uninstall, .startup: Navigation.shared.opened.contains(item)
        }
    }

    private var busy: Bool {
        switch item {
        case .overview: CheckupStore.shared.isRunning
        case .junk: JunkStore.shared.isScanning
        case .protection: ProtectionStore.shared.isScanning
        case .performance: PerformanceStore.shared.isScanning
        case .speed: SpeedStore.shared.isRunning
        case .updates: AppUpdatesStore.shared.isChecking
        case .large: LargeFilesStore.shared.isScanning
        case .cloud: CloudStore.shared.isScanning
        case .uninstall, .startup: false
        }
    }

    private var progress: String? {
        switch item {
        case .overview: CheckupStore.shared.isRunning ? CheckupStore.shared.step : nil
        case .protection: ProtectionStore.shared.isScanning ? "Prüfe \(ProtectionStore.shared.progress)" : nil
        case .updates: busy ? "Frage App Store und Hersteller ab …" : nil
        case .speed: busy ? "Messe Download und Upload – etwa 20 Sekunden …" : SpeedStore.shared.error
        case .large: busy ? "Durchsuche deinen Benutzerordner …" : nil
        default: busy ? "Wird geprüft …" : nil
        }
    }

    private func start() {
        switch item {
        case .overview: Task { await CheckupStore.shared.run() }
        case .junk: Task { await JunkStore.shared.scan() }
        case .protection: Task { await ProtectionStore.shared.scan() }
        case .performance: Task { await PerformanceStore.shared.scan() }
        case .speed: Task { await SpeedStore.shared.run() }
        case .updates: Task { await AppUpdatesStore.shared.check() }
        case .large: Task { await LargeFilesStore.shared.scan() }
        case .cloud: Task { await CloudStore.shared.scan() }
        case .uninstall, .startup: Navigation.shared.opened.insert(item)
        }
    }

    @ViewBuilder private var results: some View {
        switch item {
        case .overview: OverviewView()
        case .junk: JunkView()
        case .protection: ProtectionView()
        case .performance: PerformanceView()
        case .speed: SpeedView()
        case .updates: UpdatesView()
        case .large: LargeFilesView()
        case .cloud: CloudView()
        case .uninstall: UninstallView()
        case .startup: StartupView()
        }
    }
}

// MARK: - Rundum-Check

@MainActor
@Observable
final class CheckupStore {
    static let shared = CheckupStore()
    var isRunning = false
    var step = ""
    var lastRun: Date?

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        step = "Suche Systemmüll …"
        await JunkStore.shared.scan()
        step = "Prüfe Sicherheit …"
        await ProtectionStore.shared.scan()
        step = "Messe Leistung …"
        await PerformanceStore.shared.scan()
        step = "Suche App-Updates …"
        await AppUpdatesStore.shared.check()
        lastRun = Date()
        isRunning = false
    }
}

/// Ergebnis des Rundum-Checks: je Bereich eine Karte, darunter Systemwerte.
struct OverviewView: View {
    let monitor = SystemMonitor.shared
    let junk = JunkStore.shared
    let protection = ProtectionStore.shared
    let performance = PerformanceStore.shared
    let updates = AppUpdatesStore.shared
    @State private var folders: [(String, Int64)] = []
    @State private var loadingFolders = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Rundum-Check", subtitle: summary) {
                    Button { Task { await CheckupStore.shared.run() } } label: {
                        Label("Erneut prüfen", systemImage: "arrow.clockwise")
                    }
                    .disabled(CheckupStore.shared.isRunning)
                    ReportButton(sections: ReportSection.allCases, title: "Gesamtbericht") {
                        if !CloudStore.shared.hasScanned { await CloudStore.shared.scan() }
                        if !LargeFilesStore.shared.hasScanned { await LargeFilesStore.shared.scan() }
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                    ResultCard(item: .junk, value: FileUtils.format(junk.total),
                               text: "können freigegeben werden", button: "Ansehen")
                    ResultCard(item: .protection,
                               value: protection.threatCount + protection.problemChecks == 0 ? "Sicher" : "\(protection.threatCount + protection.problemChecks) Punkte",
                               text: protection.threatCount + protection.problemChecks == 0 ? "keine Bedrohungen gefunden" : "solltest du dir ansehen",
                               button: "Ansehen")
                    ResultCard(item: .performance,
                               value: performance.problemCount == 0 ? "Gut" : "\(performance.problemCount) Hinweise",
                               text: performance.problemCount == 0 ? "alles im grünen Bereich" : "bremsen deinen Mac evtl.",
                               button: "Ansehen")
                    ResultCard(item: .updates,
                               value: updates.available.isEmpty ? "Aktuell" : "\(updates.available.count) Updates",
                               text: updates.available.isEmpty ? "alle erkannten Apps sind aktuell" : "für deine Apps verfügbar",
                               button: "Ansehen")
                }
                .padding(.horizontal, 24)

                VStack(alignment: .leading, spacing: 14) {
                    Text("Dein Mac gerade").font(.headline).foregroundStyle(.white)
                    StatBar(title: "Festplatte", icon: "internaldrive", fraction: monitor.diskUsedFraction,
                            detail: "\(FileUtils.format(monitor.diskFree)) frei von \(FileUtils.format(monitor.diskTotal))")
                    StatBar(title: "Arbeitsspeicher", icon: "memorychip", fraction: monitor.memFraction,
                            detail: "\(FileUtils.format(Int64(monitor.memUsed))) von \(FileUtils.format(Int64(monitor.memTotal)))")
                    StatBar(title: "Prozessor", icon: "cpu", fraction: monitor.cpu, detail: "\(Int(monitor.cpu * 100)) %")
                    if let b = monitor.battery {
                        StatBar(title: monitor.charging ? "Akku (lädt)" : "Akku", icon: monitor.charging ? "battery.100.bolt" : "battery.75",
                                fraction: Double(b) / 100, detail: "\(b) %")
                    }
                }
                .glassCard()
                .padding(.horizontal, 24)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Was belegt deinen Benutzerordner?").font(.headline).foregroundStyle(.white)
                    if loadingFolders {
                        ProgressView("Ordner werden gemessen …").frame(maxWidth: .infinity).padding()
                    } else if folders.isEmpty {
                        Button("Ordnergrößen messen") { Task { await loadFolders() } }
                    } else {
                        let maxSize = folders.first?.1 ?? 1
                        ForEach(folders, id: \.0) { name, size in
                            HStack {
                                Text(name).frame(width: 150, alignment: .leading)
                                GeometryReader { g in
                                    Capsule().fill(.white.opacity(0.75))
                                        .frame(width: max(3, g.size.width * Double(size) / Double(maxSize)))
                                }
                                .frame(height: 8)
                                Text(FileUtils.format(size)).monospacedDigit().frame(width: 80, alignment: .trailing)
                            }
                        }
                    }
                }
                .glassCard()
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
    }

    private var summary: String {
        guard let d = CheckupStore.shared.lastRun else { return "" }
        return "Geprüft um \(d.formatted(date: .omitted, time: .shortened))"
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

/// Karte im Rundum-Check, in der Farbe des jeweiligen Bereichs.
private struct ResultCard: View {
    let item: SidebarItem
    let value: String
    let text: String
    let button: String
    @State private var hover = false

    var body: some View {
        let theme = ModuleTheme.of(item)
        Button { Navigation.shared.selection = item } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: item.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(LinearGradient(colors: [theme.glow, theme.base], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .shadow(color: theme.glow.opacity(0.5), radius: 10)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.rawValue).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                    Text(value).font(.system(size: 26, weight: .semibold)).foregroundStyle(.white)
                    Text(text).font(.callout).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(hover ? 0.9 : 0.4)).padding(.top, 16)
            }
            .padding(18)
            .background(
                LinearGradient(colors: [theme.base.opacity(0.55), theme.deep.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(hover ? 0.35 : 0.15)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

extension View {
    /// Halbdurchsichtige Karte für Inhalte auf dem Farbverlauf.
    func glassCard() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

// MARK: - Systemmüll

struct JunkView: View {
    @Bindable var store = JunkStore.shared
    @State private var confirm = false
    @State private var expanded: Set<String> = []

    var body: some View {
        ResultPage {
            PageHeader(title: "Systemmüll",
                       subtitle: "\(FileUtils.format(store.total)) gefunden · \(FileUtils.format(store.selectedSize)) ausgewählt") {
                Button { Task { await store.scan() } } label: { Label("Erneut prüfen", systemImage: "arrow.clockwise") }
                    .disabled(store.isScanning || store.isCleaning)
                ReportButton(sections: [.junk])
            }
        } content: {
            if let m = store.message { MessageBanner(text: m) }
            if store.isScanning {
                ProgressView("Wird geprüft …").frame(maxWidth: .infinity).padding(40)
            } else if store.categories.allSatisfy({ $0.items.isEmpty }) {
                GlassSection(title: nil) { EmptyHint(icon: "sparkles", text: "Kein Systemmüll gefunden") }
            } else {
                ForEach($store.categories) { $cat in
                    if !cat.items.isEmpty { categoryCard($cat) }
                }
            }
        } dock: {
            ActionDock(item: .junk, title: "Aufräumen",
                       caption: store.selectedSize > 0 ? "\(FileUtils.format(store.selectedSize)) ausgewählt" : "Nichts ausgewählt",
                       enabled: store.selectedSize > 0, busy: store.isCleaning) { confirm = true }
        }
        .confirmationDialog("\(FileUtils.format(store.selectedSize)) in den Papierkorb verschieben?", isPresented: $confirm) {
            Button("In den Papierkorb") { Task { await store.clean() } }
        } message: {
            Text("Die Dateien landen im Papierkorb. Du kannst sie von dort zurücklegen, bis du ihn leerst.")
        }
    }

    private func categoryCard(_ cat: Binding<JunkCategory>) -> some View {
        let c = cat.wrappedValue
        let open = expanded.contains(c.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Toggle("", isOn: Binding(
                    get: { c.items.allSatisfy(\.selected) },
                    set: { v in for i in cat.wrappedValue.items.indices { cat.wrappedValue.items[i].selected = v } }
                )).labelsHidden().toggleStyle(.checkbox)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if open { expanded.remove(c.id) } else { expanded.insert(c.id) }
                    }
                } label: {
                    HStack(spacing: 12) {
                        IconChip(symbol: c.icon, item: .junk, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.title).font(.headline).foregroundStyle(.white)
                            Text(c.detail).font(.caption).foregroundStyle(.white.opacity(0.65))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(FileUtils.format(c.total)).font(.system(size: 17, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                            Text("\(c.items.count) Einträge").font(.caption).foregroundStyle(.white.opacity(0.6))
                        }
                        Image(systemName: "chevron.down").foregroundStyle(.white.opacity(0.7))
                            .rotationEffect(.degrees(open ? 0 : -90))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(c.title) \(open ? "zuklappen" : "aufklappen")")
            }
            .padding(14)
            if open {
                RowDivider()
                LazyVStack(spacing: 0) {
                    ForEach(cat.items) { $item in
                        FileRow(item: $item)
                        RowDivider()
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

// MARK: - Große Dateien

struct LargeFilesView: View {
    @Bindable var store = LargeFilesStore.shared
    @State private var confirm = false

    var body: some View {
        ResultPage {
            PageHeader(title: "Große Dateien", subtitle: "\(store.items.count) Dateien · \(FileUtils.format(store.total))") {
                Picker("", selection: $store.minMB) {
                    Text("ab 100 MB").tag(100); Text("ab 500 MB").tag(500); Text("ab 1 GB").tag(1000); Text("ab 5 GB").tag(5000)
                }.labelsHidden().frame(width: 110)
                Picker("", selection: $store.age) {
                    Text("alle").tag(0); Text("unbenutzt > 3 Monate").tag(90); Text("unbenutzt > 1 Jahr").tag(365)
                }.labelsHidden().frame(width: 170)
                Button { Task { await store.scan() } } label: { Label("Suchen", systemImage: "magnifyingglass") }
                    .disabled(store.isScanning)
                ReportButton(sections: [.large])
            }
        } content: {
            if let m = store.message { MessageBanner(text: m) }
            if store.isScanning {
                ProgressView("Benutzerordner wird durchsucht …").frame(maxWidth: .infinity).padding(40)
            } else if store.items.isEmpty {
                GlassSection(title: nil) { EmptyHint(icon: "checkmark.circle", text: "Keine Dateien gefunden") }
            } else {
                GlassSection(title: "Größte zuerst", icon: "arrow.down") {
                    LazyVStack(spacing: 0) {
                        ForEach($store.items) { $item in
                            FileRow(item: $item)
                            RowDivider()
                        }
                    }
                }
            }
        } dock: {
            ActionDock(item: .large, title: "Entfernen",
                       caption: store.selectedSize > 0 ? "\(FileUtils.format(store.selectedSize)) ausgewählt" : "Dateien zum Entfernen anhaken",
                       enabled: store.selectedSize > 0) { confirm = true }
        }
        .confirmationDialog("\(FileUtils.format(store.selectedSize)) in den Papierkorb verschieben?", isPresented: $confirm) {
            Button("In den Papierkorb") { Task { await store.remove() } }
        }
    }
}
