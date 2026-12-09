import SwiftUI

@main
struct MacPutzApp: App {
    init() {
        _ = SystemMonitor.shared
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
