import AppKit
import SwiftUI

/// Symbol in der Menüleiste: Funken plus CPU-Last.
struct MenuBarLabel: View {
    let monitor = SystemMonitor.shared
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
            Text("\(Int(monitor.cpu * 100))%").monospacedDigit()
        }
    }
}

/// Fenster, das sich beim Klick auf das Menüleisten-Symbol öffnet.
struct MenuBarView: View {
    let monitor = SystemMonitor.shared
    let junk = JunkStore.shared
    let protection = ProtectionStore.shared
    let updates = UpdateService.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(Color.accentColor)
                Text("MacPutz").font(.headline)
                Spacer()
                Text(Date.now, format: .dateTime.hour().minute()).foregroundStyle(.secondary).font(.caption)
            }

            StatBar(title: "Prozessor", icon: "cpu", fraction: monitor.cpu, detail: "\(Int(monitor.cpu * 100)) %")
            StatBar(title: "Arbeitsspeicher", icon: "memorychip", fraction: monitor.memFraction,
                    detail: "\(FileUtils.format(Int64(monitor.memUsed))) / \(FileUtils.format(Int64(monitor.memTotal)))")
            StatBar(title: "Festplatte", icon: "internaldrive", fraction: monitor.diskUsedFraction,
                    detail: "\(FileUtils.format(monitor.diskFree)) frei")
            if let b = monitor.battery {
                StatBar(title: monitor.charging ? "Akku (lädt)" : "Akku",
                        icon: monitor.charging ? "battery.100.bolt" : "battery.75",
                        fraction: Double(b) / 100, detail: "\(b) %")
            }

            Divider()

            HStack {
                Image(systemName: "trash").frame(width: 18)
                if junk.isScanning {
                    Text("Systemmüll wird geprüft …")
                    Spacer()
                    ProgressView().controlSize(.small)
                } else if junk.hasScanned {
                    Text("Systemmüll: \(FileUtils.format(junk.total))")
                    Spacer()
                    Button("Ansehen") { open(.junk) }
                } else {
                    Text("Systemmüll")
                    Spacer()
                    Button("Prüfen") { Task { await junk.scan() } }
                }
            }
            .font(.callout)

            HStack {
                Image(systemName: "shield.lefthalf.filled").frame(width: 18)
                if protection.isScanning {
                    Text("Schutzscan läuft …")
                    Spacer()
                    ProgressView().controlSize(.small)
                } else if protection.lastScan != nil {
                    let n = protection.threatCount + protection.problemChecks
                    Text(n == 0 ? "Schutz: alles in Ordnung" : "Schutz: \(n) Punkte prüfen")
                        .foregroundStyle(n == 0 ? Color.primary : Color.orange)
                    Spacer()
                    Button("Ansehen") { open(.protection) }
                } else {
                    Text("Schutz")
                    Spacer()
                    Button("Scannen") { Task { await protection.scan() } }
                }
            }
            .font(.callout)

            Divider()

            HStack {
                Button { open(.overview) } label: { Label("MacPutz öffnen", systemImage: "macwindow") }
                Spacer()
                Menu {
                    Button("Nach Updates suchen …") { updates.checkForUpdates() }
                        .disabled(!updates.canCheckForUpdates)
                    Divider()
                    Button("MacPutz beenden") { NSApp.terminate(nil) }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func open(_ item: SidebarItem) {
        Navigation.shared.selection = item
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
