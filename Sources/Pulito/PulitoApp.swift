import SwiftUI

@main
struct PulitoApp: App {
    init() {
        _ = SystemMonitor.shared
        // `Pulito --report bericht.md`: alle Scans ausführen, Bericht schreiben, beenden.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--report"), args.count > i + 1 {
            let path = args[i + 1]
            Task { @MainActor in
                await ProtectionStore.shared.scan()
                await JunkStore.shared.scan()
                await LargeFilesStore.shared.scan()
                await CloudStore.shared.scan()
                await PerformanceStore.shared.scan()
                await AppUpdatesStore.shared.check()
                let text = await Report.build(ReportSection.allCases)
                try? text.write(toFile: path, atomically: true, encoding: .utf8)
                exit(0)
            }
            return
        }
        Self.renameOldBundle()
        _ = UpdateService.shared
    }

    /// Die App hieß bis 1.3 „MacPutz“. Sparkle ersetzt beim Update nur den Inhalt, nicht den Namen –
    /// deshalb benennt sich die App beim ersten Start selbst in „Pulito.app“ um.
    private static func renameOldBundle() {
        let current = Bundle.main.bundleURL
        guard current.lastPathComponent == "MacPutz.app" else { return }
        let target = current.deletingLastPathComponent().appendingPathComponent("Pulito.app")
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        guard (try? FileManager.default.moveItem(at: current, to: target)) != nil else { return }
        // Neu starten, damit App und Updater den neuen Pfad verwenden.
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-n", target.path]
        try? open.run()
        exit(0)
    }

    var body: some Scene {
        Window("Pulito", id: "main") {
            ContentView()
        }
        .defaultSize(width: 1120, height: 720)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Nach Updates suchen …") { UpdateService.shared.checkForUpdates() }
            }
        }

        MenuBarExtra {
            MenuBarView()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
    }
}

struct SettingsView: View {
    @State private var autoCheck = UpdateService.shared.automaticallyChecks

    var body: some View {
        Form {
            LabeledContent("Version", value: UpdateService.shared.currentVersion)
            Toggle("Automatisch nach Updates suchen", isOn: $autoCheck)
                .onChange(of: autoCheck) { _, v in UpdateService.shared.automaticallyChecks = v }
            Button("Jetzt nach Updates suchen …") { UpdateService.shared.checkForUpdates() }
        }
        .padding(20)
        .frame(width: 380)
    }
}
