import SwiftUI

struct CloudView: View {
    @Bindable var store = CloudStore.shared
    @State private var confirm = false

    var body: some View {
        ResultPage {
            PageHeader(title: "Cloud", subtitle: subtitle) {
                Picker("", selection: $store.age) {
                    Text("alle").tag(0); Text("unbenutzt > 1 Monat").tag(30); Text("unbenutzt > 3 Monate").tag(90); Text("unbenutzt > 1 Jahr").tag(365)
                }.labelsHidden().frame(width: 180)
                Button { Task { await store.scan() } } label: { Label("Erneut prüfen", systemImage: "arrow.clockwise") }
                    .disabled(store.isScanning || store.isEvicting)
                ReportButton(sections: [.cloud])
            }
        } content: {
            if let m = store.message { MessageBanner(text: m) }
            if store.isScanning {
                ProgressView("Cloud-Ordner werden geprüft …").frame(maxWidth: .infinity).padding(40)
            } else if store.providers.isEmpty {
                GlassSection(title: nil) { EmptyHint(icon: "icloud.slash", text: "Keine Cloud-Dienste gefunden") }
            } else {
                ForEach($store.providers) { $p in providerCard($p) }
                Text("Nur die lokale Kopie wird entfernt – in der Cloud wird nichts gelöscht. Ordner, die du auf „Immer offline verfügbar“ gestellt hast, lädt der Cloud-Dienst eventuell wieder herunter.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        } dock: {
            ActionDock(item: .cloud, title: "Download\nentfernen",
                       caption: store.selectedSize > 0 ? "\(FileUtils.format(store.selectedSize)) freigeben" : "Dateien zum Entladen anhaken",
                       enabled: store.selectedSize > 0, busy: store.isEvicting) { confirm = true }
        }
        .confirmationDialog("Lokale Kopien entfernen und \(FileUtils.format(store.selectedSize)) freigeben?", isPresented: $confirm) {
            Button("Download entfernen") { Task { await store.evictSelected() } }
        } message: {
            Text("Die Dateien bleiben in der Cloud und erscheinen weiter im Finder. Beim nächsten Öffnen werden sie wieder heruntergeladen.")
        }
    }

    private func providerCard(_ binding: Binding<CloudProvider>) -> some View {
        let p = binding.wrappedValue
        return GlassSection(title: p.name, icon: p.icon) {
            if p.mirrorHint != nil {
                Text("\(FileUtils.format(p.mirroredSize)) lokal · gespiegelt").font(.caption).foregroundStyle(.white.opacity(0.7))
            } else if p.error == nil {
                HStack(spacing: 10) {
                    Text("\(FileUtils.format(p.localSize)) lokal · \(p.cloudOnlyCount) nur in der Cloud")
                        .font(.caption).foregroundStyle(.white.opacity(0.7))
                    if !p.items.isEmpty {
                        Button("Alle") { store.selectAll(in: p.id, true) }
                        Button("Keine") { store.selectAll(in: p.id, false) }
                    }
                }
                .buttonStyle(GlassButtonStyle())
            }
        } content: {
            if let hint = p.mirrorHint {
                VStack(alignment: .leading, spacing: 8) {
                    Label("\(FileUtils.format(p.mirroredSize)) liegen lokal in ~/\(p.root.lastPathComponent)", systemImage: "externaldrive.fill")
                        .font(.body.weight(.semibold)).foregroundStyle(.white)
                    Text(hint).font(.callout).foregroundStyle(.white.opacity(0.75))
                    Button("Im Finder zeigen") { FileUtils.revealInFinder(p.root) }.buttonStyle(GlassButtonStyle())
                }
                .padding(.vertical, 4)
            } else if let err = p.error {
                Label(err, systemImage: "lock.fill").font(.callout).foregroundStyle(Color(hex: 0xFFD27A))
            } else if p.items.isEmpty {
                Text(p.cloudOnlyCount == 0 ? "In diesem Cloud-Ordner liegen keine Dateien."
                                           : "Keine heruntergeladenen Dateien – alles liegt nur in der Cloud.")
                    .foregroundStyle(.white.opacity(0.7)).padding(.vertical, 4)
            } else {
                let visible = p.items.filter(store.matchesAge)
                if visible.isEmpty {
                    Text("Keine Dateien, die so lange nicht benutzt wurden.").foregroundStyle(.white.opacity(0.7))
                }
                LazyVStack(spacing: 0) {
                    ForEach(binding.items) { $item in
                        if store.matchesAge(item) {
                            FileRow(item: $item, displayPath: relativePath(item.url, in: p))
                            RowDivider()
                        }
                    }
                }
            }
            if p.notUploaded > 0 {
                Text("\(p.notUploaded) Dateien sind noch nicht hochgeladen und werden deshalb nicht angeboten.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6)).padding(.top, 4)
            }
        }
    }

    private var subtitle: String {
        var text = "\(FileUtils.format(store.localSize)) entladbar"
        if store.mirroredSize > 0 { text += " · \(FileUtils.format(store.mirroredSize)) gespiegelt" }
        return text
    }

    private func relativePath(_ url: URL, in p: CloudProvider) -> String {
        let folder = url.deletingLastPathComponent().path
        let rel = folder.hasPrefix(p.root.path) ? String(folder.dropFirst(p.root.path.count)) : folder
        return p.name + rel
    }
}
