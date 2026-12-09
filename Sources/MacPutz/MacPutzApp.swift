import SwiftUI

@main
struct MacPutzApp: App {
    init() {
        _ = SystemMonitor.shared
        // `MacPutz --report bericht.md`: alle Scans ausführen, Bericht schreiben, beenden.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--report"), args.count > i + 1 {
            let path = args[i + 1]
            Task { @MainActor in
                await ProtectionStore.shared.scan()
                await JunkStore.shared.scan()
                await LargeFilesStore.shared.scan()
                let text = await Report.build(ReportSection.allCases)
                try? text.write(toFile: path, atomically: true, encoding: .utf8)
                exit(0)
            }
            return
        }
        _ = UpdateService.shared
    }

    var body: some Scene {
        Window("MacPutz", id: "main") {
            ContentView()
        }
        .defaultSize(width: 1000, height: 660)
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
