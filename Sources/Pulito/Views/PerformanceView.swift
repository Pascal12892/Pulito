import AppKit
import SwiftUI

struct PerformanceView: View {
    let store = PerformanceStore.shared
    @State private var confirmTask: MaintenanceTask?
    @State private var confirmQuit: ProcessGroup?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Leistung", subtitle: subtitle) {
                Button { Task { await store.scan() } } label: {
                    Label(store.lastScan == nil ? "Scan starten" : "Erneut scannen", systemImage: "speedometer")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isScanning)
                ReportButton(sections: [.performance]) { if store.lastScan == nil { await store.scan() } }
                    .disabled(store.isScanning)
            }
            if let m = store.message {
                Text(m).font(.callout).padding(8).frame(maxWidth: .infinity).background(.green.opacity(0.15))
            }
            if store.isScanning {
                ProgressView("Leistung wird geprüft …").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    if store.lastScan == nil {
                        Section {
                            VStack(spacing: 10) {
                                Image(systemName: "speedometer").font(.system(size: 44)).foregroundStyle(.secondary)
                                Text("Leistungsscan").font(.title2.bold())
                                Text("Prüft Speicherdruck, Auslagerung, Temperatur, freien Platz und Laufzeit, zeigt die größten Verbraucher und bietet Wartungsaufgaben an.")
                                    .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 460)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 20)
                        }
                    } else {
                        Section("Zustand") {
                            ForEach(store.checks) { CheckRow(check: $0) }
                        }
                        Section {
                            ForEach(store.topCPU) { g in
                                ProcessRow(group: g, metric: String(format: "%.0f %%", g.cpu)) { confirmQuit = g }
                            }
                        } header: {
                            HStack {
                                Text("Größte Verbraucher – Prozessor")
                                Spacer()
                                Button("Aktualisieren") { Task { await store.refreshProcesses() } }
                                    .buttonStyle(.borderless).font(.caption)
                            }
                        }
                        Section("Größte Verbraucher – Arbeitsspeicher") {
                            ForEach(store.topMemory) { g in
                                ProcessRow(group: g, metric: FileUtils.format(g.memory)) { confirmQuit = g }
                            }
                        }
                    }
                    Section("Wartung") {
                        ForEach(PerformanceScanner.tasks) { task in
                            TaskRow(task: task, lastRun: store.lastRun(task), running: store.running == task.id,
                                    disabled: store.running != nil) { confirmTask = task }
                        }
                        Text("Aufgaben mit 🔒 brauchen dein Admin-Passwort – macOS fragt danach in einem eigenen Fenster.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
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
        guard let d = store.lastScan, !store.isScanning else { return "Was deinen Mac bremst – und was dagegen hilft." }
        let n = store.problemCount
        return (n == 0 ? "Alles im grünen Bereich" : "\(n) Punkte prüfen") + " · zuletzt \(d.formatted(date: .omitted, time: .shortened))"
    }
}

private struct CheckRow: View {
    let check: PerfCheck
    var color: Color {
        switch check.status {
        case .ok: .green
        case .info: .blue
        case .warn: .orange
        case .bad: .red
        }
    }
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: check.status == .ok ? "checkmark.circle.fill" : check.status == .info ? "info.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(color).font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Image(systemName: check.icon).foregroundStyle(.secondary).frame(width: 16)
                    Text(check.title).font(.body.weight(.medium))
                }
                Text(check.advice).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(check.value).monospacedDigit().foregroundStyle(check.status >= .warn ? color : .primary)
        }
        .padding(.vertical, 3)
    }
}

private struct ProcessRow: View {
    let group: ProcessGroup
    let metric: String
    let onQuit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let url = group.bundleURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
            } else {
                Image(systemName: "terminal").frame(width: 20)
            }
            Text(group.name).lineLimit(1)
            if group.processes > 1 {
                Text("\(group.processes) Prozesse").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(metric).monospacedDigit()
            if PerformanceStore.isQuittable(group) {
                Button("Beenden", action: onQuit).controlSize(.small)
            }
        }
    }
}

private struct TaskRow: View {
    let task: MaintenanceTask
    let lastRun: Date?
    let running: Bool
    let disabled: Bool
    let onRun: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: task.icon).foregroundStyle(Color.accentColor).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(task.title).font(.body.weight(.medium))
                    if task.needsAdmin { Text("🔒").font(.caption) }
                }
                Text(task.detail).font(.caption).foregroundStyle(.secondary)
                if let lastRun {
                    Text("Zuletzt: \(lastRun.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            if running {
                ProgressView().controlSize(.small)
            } else {
                Button("Ausführen", action: onRun).disabled(disabled)
            }
        }
        .padding(.vertical, 3)
    }
}
