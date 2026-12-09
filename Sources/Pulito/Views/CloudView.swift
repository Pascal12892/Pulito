import SwiftUI

struct CloudView: View {
    @Bindable var store = CloudStore.shared
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Cloud", subtitle: subtitle) {
                Picker("Unbenutzt", selection: $store.age) {
                    Text("egal").tag(0); Text("> 1 Monat").tag(30); Text("> 3 Monate").tag(90); Text("> 1 Jahr").tag(365)
                }.frame(width: 170)
                Button { Task { await store.scan() } } label: { Label("Prüfen", systemImage: "magnifyingglass") }
                    .disabled(store.isScanning || store.isEvicting)
                ReportButton(sections: [.cloud]) { if !store.hasScanned { await store.scan() } }
                    .disabled(store.isScanning || store.isEvicting)
                Button { confirm = true } label: { Label("Download entfernen", systemImage: "icloud.and.arrow.up") }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedSize == 0 || store.isScanning || store.isEvicting)
            }
            if let m = store.message {
                Text(m).font(.callout).padding(8).frame(maxWidth: .infinity).background(.green.opacity(0.15))
            }
            if store.isScanning || store.isEvicting {
                Spacer()
                ProgressView(store.isEvicting ? "Lokale Kopien werden entfernt …" : "Cloud-Ordner werden geprüft …")
                Spacer()
            } else if !store.hasScanned {
                VStack(spacing: 12) {
                    Image(systemName: "icloud").font(.system(size: 48)).foregroundStyle(.secondary)
                    Text("Cloud-Bereinigung").font(.title2.bold())
                    Text("Findet Dateien aus iCloud Drive, Google Drive, OneDrive, Dropbox & Co., die auf deinem Mac gespeichert sind. „Download entfernen“ gibt den Platz frei – die Dateien bleiben in der Cloud und laden beim Öffnen wieder herunter.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 480)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.providers.isEmpty {
                EmptyHint(icon: "icloud.slash", text: "Keine Cloud-Dienste gefunden")
            } else {
                List {
                    ForEach($store.providers) { $p in
                        Section {
                            if let hint = p.mirrorHint {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label("\(FileUtils.format(p.mirroredSize)) liegen lokal in ~/\(p.root.lastPathComponent)", systemImage: "externaldrive.fill")
                                        .font(.body.weight(.medium))
                                    Text(hint).font(.callout).foregroundStyle(.secondary)
                                    Button("Im Finder zeigen") { FileUtils.revealInFinder(p.root) }
                                }
                                .padding(.vertical, 4)
                            } else if let err = p.error {
                                Label(err, systemImage: "lock.fill").font(.callout).foregroundStyle(.orange)
                            } else if p.items.isEmpty && p.cloudOnlyCount == 0 {
                                Text("In diesem Cloud-Ordner liegen keine Dateien.").foregroundStyle(.secondary)
                            } else if p.items.isEmpty {
                                Text("Keine heruntergeladenen Dateien – alles liegt nur in der Cloud.").foregroundStyle(.secondary)
                            } else {
                                let visible = p.items.filter(store.matchesAge)
                                if visible.isEmpty {
                                    Text("Keine Dateien, die so lange nicht benutzt wurden.").foregroundStyle(.secondary)
                                }
                                ForEach($p.items) { $item in
                                    if store.matchesAge(item) {
                                        FileRow(item: $item, displayPath: relativePath(item.url, in: p))
                                    }
                                }
                            }
                            if p.notUploaded > 0 {
                                Text("\(p.notUploaded) Dateien sind noch nicht hochgeladen und werden deshalb nicht angeboten.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } header: {
                            HStack {
                                Image(systemName: p.icon)
                                Text(p.name).font(.headline)
                                Spacer()
                                if p.mirrorHint != nil {
                                    Text("\(FileUtils.format(p.mirroredSize)) lokal · gespiegelt").font(.caption).foregroundStyle(.secondary)
                                } else if p.error == nil {
                                    Text("\(FileUtils.format(p.localSize)) lokal · \(p.items.count) Dateien · \(p.cloudOnlyCount) nur in der Cloud")
                                        .font(.caption).foregroundStyle(.secondary)
                                    if !p.items.isEmpty {
                                        Button("Alle") { store.selectAll(in: p.id, true) }.buttonStyle(.borderless).font(.caption)
                                        Button("Keine") { store.selectAll(in: p.id, false) }.buttonStyle(.borderless).font(.caption)
                                    }
                                }
                            }
                        }
                    }
                    Section {
                        Text("Nur die lokale Kopie wird entfernt – in der Cloud wird nichts gelöscht. Ordner, die du auf „Immer offline verfügbar“ gestellt hast, lädt der Cloud-Dienst eventuell wieder herunter.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .confirmationDialog("Lokale Kopien entfernen und \(FileUtils.format(store.selectedSize)) freigeben?", isPresented: $confirm) {
            Button("Download entfernen") { Task { await store.evictSelected() } }
        } message: {
            Text("Die Dateien bleiben in der Cloud und erscheinen weiter im Finder. Beim nächsten Öffnen werden sie wieder heruntergeladen.")
        }
    }

    private var subtitle: String {
        guard store.hasScanned else { return "Platz schaffen, ohne etwas aus der Cloud zu löschen." }
        var text = "\(FileUtils.format(store.localSize)) entladbar"
        if store.mirroredSize > 0 { text += " · \(FileUtils.format(store.mirroredSize)) gespiegelt" }
        if store.selectedSize > 0 { text += " · \(FileUtils.format(store.selectedSize)) ausgewählt" }
        return text
    }

    private func relativePath(_ url: URL, in p: CloudProvider) -> String {
        let folder = url.deletingLastPathComponent().path
        let rel = folder.hasPrefix(p.root.path) ? String(folder.dropFirst(p.root.path.count)) : folder
        return p.name + rel
    }
}
