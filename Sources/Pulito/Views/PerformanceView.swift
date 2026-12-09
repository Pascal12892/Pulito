import AppKit
import SwiftUI

struct PerformanceView: View {
    let store = PerformanceStore.shared
    @State private var confirmTask: MaintenanceTask?
    @State private var confirmQuit: ProcessGroup?

    var body: some View {
        ResultPage {
            PageHeader(title: "Leistung", subtitle: subtitle) {
                Button { Task { await store.scan() } } label: { Label("Erneut scannen", systemImage: "arrow.clockwise") }
                    .disabled(store.isScanning)
                ReportButton(sections: [.performance]).disabled(store.isScanning)
            }
        } content: {
            if let m = store.message { MessageBanner(text: m) }
            if store.isScanning {
                ProgressView("Leistung wird geprüft …").frame(maxWidth: .infinity).padding(40)
            } else {
                // Zustand als Kacheln
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], spacing: 12) {
                    ForEach(store.checks) { CheckTile(check: $0) }
                }

                HStack(alignment: .top, spacing: 16) {
                    GlassSection(title: "Prozessor", icon: "cpu") {
                        Button("Aktualisieren") { Task { await store.refreshProcesses() } }.buttonStyle(GlassButtonStyle())
                    } content: {
                        ForEach(store.topCPU) { g in
                            ProcessRow(group: g, metric: String(format: "%.0f %%", g.cpu)) { confirmQuit = g }
                            RowDivider()
                        }
                    }
                    GlassSection(title: "Arbeitsspeicher", icon: "memorychip") {
                        ForEach(store.topMemory) { g in
                            ProcessRow(group: g, metric: FileUtils.format(g.memory)) { confirmQuit = g }
                            RowDivider()
                        }
                    }
                }

                GlassSection(title: "Wartung", icon: "wrench.and.screwdriver") {
                    ForEach(PerformanceScanner.tasks) { task in
                        TaskRow(task: task, lastRun: store.lastRun(task), running: store.running == task.id,
                                disabled: store.running != nil) { confirmTask = task }
                        RowDivider()
                    }
                    Text("Aufgaben mit 🔒 brauchen dein Admin-Passwort – macOS fragt danach in einem eigenen Fenster.")
                        .font(.caption).foregroundStyle(.white.opacity(0.6)).padding(.top, 8)
                }
            }
        }
        .confirmationDialog("„\(confirmTask?.title ?? "")“ ausführen?",
                            isPresented: Binding(get: { confirmTask != nil }, set: { if !$0 { confirmTask = nil } })) {
            Button("Ausführen") {
                guard let t = confirmTask else { return }
                Task { await store.run(t) }
            }
        } message: {
            Text(confirmTask?.detail ?? "")
        }
        .confirmationDialog("„\(confirmQuit?.name ?? "")“ beenden?",
                            isPresented: Binding(get: { confirmQuit != nil }, set: { if !$0 { confirmQuit = nil } })) {
            Button("Beenden") {
                guard let g = confirmQuit else { return }
                store.quit(g)
            }
        } message: {
            Text("Die App wird normal beendet und fragt bei ungesicherten Änderungen nach.")
        }
    }

    private var subtitle: String {
        guard let d = store.lastScan, !store.isScanning else { return "" }
        let n = store.problemCount
        return (n == 0 ? "Alles im grünen Bereich" : "\(n) Punkte prüfen") + " · zuletzt \(d.formatted(date: .omitted, time: .shortened))"
    }
}

private struct CheckTile: View {
    let check: PerfCheck
    var color: Color {
        switch check.status {
        case .ok: Color(hex: 0x7CF0AE)
        case .info: Color(hex: 0x8FD6FF)
        case .warn: Color(hex: 0xFFC46B)
        case .bad: Color(hex: 0xFF6B6B)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                IconChip(symbol: check.icon, item: .performance, size: 30)
                Spacer()
                Image(systemName: check.status == .ok ? "checkmark.circle.fill" : check.status == .info ? "info.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(color)
            }
            Text(check.title).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.75))
            Text(check.value).font(.system(size: 19, weight: .semibold)).foregroundStyle(check.status >= .warn ? color : .white)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(check.advice).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

private struct ProcessRow: View {
    let group: ProcessGroup
    let metric: String
    let onQuit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let url = group.bundleURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
            } else {
                Image(systemName: "terminal").foregroundStyle(.white.opacity(0.7)).frame(width: 22)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(group.name).foregroundStyle(.white).lineLimit(1)
                if group.processes > 1 {
                    Text("\(group.processes) Prozesse").font(.caption2).foregroundStyle(.white.opacity(0.55))
                }
            }
            Spacer()
            Text(metric).monospacedDigit().foregroundStyle(.white)
            if PerformanceStore.isQuittable(group) {
                Button("Beenden", action: onQuit).buttonStyle(GlassButtonStyle())
            }
        }
        .padding(.vertical, 6)
    }
}

private struct TaskRow: View {
    let task: MaintenanceTask
    let lastRun: Date?
    let running: Bool
    let disabled: Bool
    let onRun: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            IconChip(symbol: task.icon, item: .performance, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(task.title).font(.body.weight(.medium)).foregroundStyle(.white)
                    if task.needsAdmin { Text("🔒").font(.caption) }
                }
                Text(task.detail).font(.caption).foregroundStyle(.white.opacity(0.65))
                if let lastRun {
                    Text("Zuletzt: \(lastRun.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.white.opacity(0.45))
                }
            }
            Spacer()
            if running {
                ProgressView().controlSize(.small)
            } else {
                Button("Ausführen", action: onRun).buttonStyle(GlassButtonStyle()).disabled(disabled)
            }
        }
        .padding(.vertical, 8)
    }
}
