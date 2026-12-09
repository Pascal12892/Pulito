import Foundation
import Observation

/// Ein Cloud-Dienst mit lokal heruntergeladenen Dateien.
struct CloudProvider: Identifiable {
    var id: URL { root }
    let root: URL
    let name: String
    let icon: String
    var items: [CleanItem] = []       // lokal vorhandene Dateien
    var cloudOnlyCount = 0            // nur in der Cloud, belegen lokal nichts
    var cloudOnlySize: Int64 = 0
    var notUploaded = 0               // noch nicht hochgeladen – nicht freigebbar
    var error: String?
    /// Gesetzt bei Diensten im Modus „Spiegeln“: alles liegt lokal, einzelnes Entladen ist nicht möglich.
    var mirrorHint: String? = nil
    var mirroredSize: Int64 = 0

    var localSize: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { items.filter(\.selected).reduce(0) { $0 + $1.size } }
}

extension CloudProvider: @unchecked Sendable {}

enum CloudScanner {
    /// Gefundene Cloud-Dienste: iCloud Drive und alles unter ~/Library/CloudStorage
    /// (Google Drive, OneDrive, Dropbox, Box …).
    static func providers() -> [CloudProvider] {
        var list: [CloudProvider] = []
        let icloud = FileUtils.home.appendingPathComponent("Library/Mobile Documents")
        if FileManager.default.fileExists(atPath: icloud.path) {
            list.append(CloudProvider(root: icloud, name: "iCloud Drive", icon: "icloud"))
        }
        // Gespiegelte Ordner (Google Drive „Spiegeln“, ältere Dropbox/OneDrive) liegen als normale Ordner im Benutzerordner.
        let mirrors: [(String, String, String, String)] = [
            ("Meine Ablage", "Google Drive (gespiegelt)", "externaldrive.connected.to.line.below", googleHint),
            ("My Drive", "Google Drive (gespiegelt)", "externaldrive.connected.to.line.below", googleHint),
            ("Dropbox", "Dropbox (klassisch)", "shippingbox", "Dropbox speichert hier alles lokal. In Dropbox › Einstellungen › Synchronisieren „Nur online“ bzw. die Umstellung auf den neuen Cloud-Speicherort wählen, um Platz zu sparen."),
            ("OneDrive", "OneDrive (klassisch)", "cloud", "OneDrive speichert hier alles lokal. In OneDrive › Einstellungen „Dateien bei Bedarf“ aktivieren, um Platz zu sparen."),
        ]
        let hasGoogleDrive = FileManager.default.fileExists(atPath: "/Applications/Google Drive.app")
        for (folder, name, icon, hint) in mirrors {
            if name.hasPrefix("Google"), !hasGoogleDrive { continue }
            let url = FileUtils.home.appendingPathComponent(folder)
            let isLink = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
            var isDir: ObjCBool = false
            if !isLink, FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                list.append(CloudProvider(root: url, name: name, icon: icon, mirrorHint: hint))
            }
        }
        let storage = FileUtils.home.appendingPathComponent("Library/CloudStorage")
        let hasGoogleMirror = list.contains { $0.name.hasPrefix("Google Drive") }
        for dir in FileUtils.children(of: storage) where !dir.lastPathComponent.hasPrefix(".") {
            let (name, icon) = describe(dir.lastPathComponent)
            // Beim Spiegeln enthält der Streaming-Ordner nur versteckte Systemordner – dann nicht doppelt anzeigen.
            let visible = (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.filter { !$0.hasPrefix(".") }
            if name == "Google Drive", hasGoogleMirror, visible?.isEmpty == true { continue }
            list.append(CloudProvider(root: dir, name: name, icon: icon))
        }
        return list
    }

    /// Ordnernamen wie „GoogleDrive-name@gmail.com“ in einen Anzeigenamen ohne E-Mail übersetzen.
    static func describe(_ folder: String) -> (String, String) {
        let f = folder.lowercased()
        if f.hasPrefix("googledrive") { return ("Google Drive", "externaldrive.connected.to.line.below") }
        if f.hasPrefix("onedrive") { return ("OneDrive", "cloud") }
        if f.hasPrefix("dropbox") { return ("Dropbox", "shippingbox") }
        if f.hasPrefix("box") { return ("Box", "shippingbox") }
        if f.hasPrefix("pcloud") { return ("pCloud", "cloud") }
        let base = folder.split(separator: "-").first.map(String.init) ?? folder
        return (base, "cloud")
    }

    static let googleHint = "Google Drive läuft im Modus „Spiegeln“: Alle Dateien liegen vollständig auf dem Mac und lassen sich nicht einzeln entladen. Um Platz zu sparen, in Google Drive › Einstellungen › Google Drive auf „Dateien streamen“ umstellen – danach kann Pulito einzelne Downloads entfernen."

    static func scan(_ provider: CloudProvider) -> CloudProvider {
        var p = provider
        p.items = []; p.cloudOnlyCount = 0; p.cloudOnlySize = 0; p.notUploaded = 0; p.error = nil
        if p.mirrorHint != nil {
            p.mirroredSize = FileUtils.allocatedSize(of: p.root)
            return p
        }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: p.root.path)
        } catch {
            p.error = "Kein Zugriff. Erlaube Pulito den Zugriff, wenn macOS fragt – oder gib Pulito Festplattenvollzugriff (Systemeinstellungen › Datenschutz & Sicherheit)."
            return p
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isPackageKey, .isUbiquitousItemKey,
                                      .ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsUploadedKey,
                                      .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey,
                                      .contentAccessDateKey, .contentModificationDateKey]
        guard let e = FileManager.default.enumerator(at: p.root, includingPropertiesForKeys: keys,
                                                     options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                                     errorHandler: { _, _ in true }) else { return p }
        for case let url as URL in e {
            guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let isPackage = v.isPackage == true
            guard isPackage || v.isRegularFile == true else { continue }
            guard v.isUbiquitousItem == true else { continue }
            let status = v.ubiquitousItemDownloadingStatus
            if status == .notDownloaded {
                p.cloudOnlyCount += 1
                p.cloudOnlySize += Int64(v.fileSize ?? 0)
                continue
            }
            let size = isPackage ? FileUtils.allocatedSize(of: url) : Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            guard size > 0 else { continue }
            if v.ubiquitousItemIsUploaded == false {
                p.notUploaded += 1
                continue
            }
            let used = [v.contentAccessDate, v.contentModificationDate].compactMap { $0 }.max()
            p.items.append(CleanItem(url: url, size: size, selected: false, date: used))
        }
        p.items.sort { $0.size > $1.size }
        return p
    }

    /// Entfernt nur die lokale Kopie. Die Datei bleibt in der Cloud.
    static func evict(_ urls: [URL]) -> (freed: Int, failed: [URL]) {
        var failed: [URL] = []
        for u in urls {
            do { try FileManager.default.evictUbiquitousItem(at: u) } catch { failed.append(u) }
        }
        return (urls.count - failed.count, failed)
    }
}

@MainActor
@Observable
final class CloudStore {
    static let shared = CloudStore()

    var providers: [CloudProvider] = []
    var isScanning = false
    var isEvicting = false
    var hasScanned = false
    var message: String?
    /// Nur Dateien zeigen, die so viele Tage nicht benutzt wurden (0 = alle).
    var age = 0

    var localSize: Int64 { providers.reduce(0) { $0 + $1.localSize } }
    var mirroredSize: Int64 { providers.reduce(0) { $0 + $1.mirroredSize } }
    var selectedSize: Int64 { providers.reduce(0) { $0 + $1.selectedSize } }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        let found = await Task.detached { CloudScanner.providers().map(CloudScanner.scan) }.value
        providers = found
        isScanning = false
        hasScanned = true
    }

    func evictSelected() async {
        let items = providers.flatMap { $0.items.filter(\.selected) }
        guard !items.isEmpty else { return }
        isEvicting = true
        let freed = items.reduce(0) { $0 + $1.size }
        let r = await Task.detached { CloudScanner.evict(items.map(\.url)) }.value
        isEvicting = false
        message = r.failed.isEmpty
            ? "\(r.freed) Downloads entfernt, \(FileUtils.format(freed)) frei. Die Dateien bleiben in der Cloud."
            : "\(r.freed) entfernt, \(r.failed.count) nicht möglich (gerade geöffnet, noch nicht hochgeladen oder „immer offline verfügbar“)."
        await scan()
    }

    func matchesAge(_ item: CleanItem) -> Bool {
        guard age > 0 else { return true }
        guard let d = item.date else { return true }
        return Date().timeIntervalSince(d) > Double(age) * 86_400
    }

    /// Alle sichtbaren (zum Altersfilter passenden) Dateien eines Dienstes an- oder abwählen.
    func selectAll(in providerID: URL, _ on: Bool) {
        guard let i = providers.firstIndex(where: { $0.id == providerID }) else { return }
        for j in providers[i].items.indices where matchesAge(providers[i].items[j]) {
            providers[i].items[j].selected = on
        }
    }
}
