import AppKit
import Foundation
import Observation

// MARK: - Navigation

enum SidebarItem: String, CaseIterable, Identifiable {
    case overview = "Rundum-Check"
    case junk = "Systemmüll"
    case protection = "Schutz"
    case performance = "Leistung"
    case speed = "Internet"
    case uninstall = "Deinstallieren"
    case updates = "Updates"
    case large = "Große Dateien"
    case cloud = "Cloud"
    case startup = "Autostart"

    var id: Self { self }
    var icon: String {
        switch self {
        case .overview: "sparkles"
        case .junk: "trash"
        case .protection: "shield.lefthalf.filled"
        case .cloud: "icloud"
        case .performance: "speedometer"
        case .speed: "wifi"
        case .updates: "arrow.down.app"
        case .large: "doc.on.doc"
        case .uninstall: "xmark.app"
        case .startup: "power"
        }
    }
}

@MainActor
@Observable
final class Navigation {
    static let shared = Navigation()
    var selection: SidebarItem? = .overview
    /// Bereiche ohne Scan (Deinstallieren, Autostart), die schon geöffnet wurden.
    var opened: Set<SidebarItem> = []
}

// MARK: - Systemmüll

struct JunkCategory: Identifiable {
    let id: String
    let title: String
    let icon: String
    let detail: String
    var items: [CleanItem] = []

    var total: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { items.filter(\.selected).reduce(0) { $0 + $1.size } }
}

enum JunkScanner {
    private struct Source {
        let id, title, icon, detail: String
        let roots: [String]
        var filter: ((URL) -> Bool)? = nil
        var preselect = true
    }

    private static let sources: [Source] = [
        Source(id: "caches", title: "Benutzer-Caches", icon: "internaldrive",
               detail: "Zwischenspeicher von Apps. Wird bei Bedarf neu angelegt.",
               roots: ["Library/Caches"]),
        Source(id: "logs", title: "Protokolldateien", icon: "doc.text",
               detail: "Logs von Apps und Abstürzen.",
               roots: ["Library/Logs"]),
        Source(id: "xcode", title: "Xcode-Daten", icon: "hammer",
               detail: "DerivedData, alte Geräte-Support-Dateien und Simulator-Caches.",
               roots: ["Library/Developer/Xcode/DerivedData",
                       "Library/Developer/Xcode/iOS DeviceSupport",
                       "Library/Developer/Xcode/watchOS DeviceSupport",
                       "Library/Developer/CoreSimulator/Caches"]),
        Source(id: "dev", title: "Entwickler-Caches", icon: "shippingbox",
               detail: "npm-, pip- und Gradle-Caches.",
               roots: [".npm/_cacache", ".cache/pip", ".gradle/caches"]),
        Source(id: "installers", title: "Installationsdateien", icon: "externaldrive.badge.plus",
               detail: "DMG-, PKG- und ISO-Dateien in Downloads.",
               roots: ["Downloads"],
               filter: { ["dmg", "pkg", "iso", "xip", "mpkg"].contains($0.pathExtension.lowercased()) },
               preselect: false),
        Source(id: "mail", title: "Mail-Anhänge", icon: "envelope",
               detail: "Von Apple Mail heruntergeladene Anhänge (Kopien).",
               roots: ["Library/Containers/com.apple.mail/Data/Library/Mail Downloads"],
               preselect: false),
    ]

    static func scanAll() -> [JunkCategory] {
        let home = FileUtils.home
        let ownBundle = Bundle.main.bundleIdentifier ?? "local.pulito.app"
        return sources.map { s in
            var items: [CleanItem] = []
            for root in s.roots {
                for child in FileUtils.children(of: home.appendingPathComponent(root)) {
                    if child.lastPathComponent == ".DS_Store" || child.lastPathComponent == ownBundle { continue }
                    if let f = s.filter, !f(child) { continue }
                    let size = FileUtils.allocatedSize(of: child)
                    if size > 0 { items.append(CleanItem(url: child, size: size, selected: s.preselect)) }
                }
            }
            items.sort { $0.size > $1.size }
            return JunkCategory(id: s.id, title: s.title, icon: s.icon, detail: s.detail, items: items)
        }
    }
}

@MainActor
@Observable
final class JunkStore {
    static let shared = JunkStore()

    var categories: [JunkCategory] = []
    var isScanning = false
    var isCleaning = false
    var hasScanned = false
    var message: String?

    var total: Int64 { categories.reduce(0) { $0 + $1.total } }
    var selectedSize: Int64 { categories.reduce(0) { $0 + $1.selectedSize } }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        categories = await Task.detached { JunkScanner.scanAll() }.value
        isScanning = false
        hasScanned = true
    }

    func clean() async {
        let items = categories.flatMap { $0.items.filter(\.selected) }
        guard !items.isEmpty else { return }
        isCleaning = true
        let freed = items.reduce(0) { $0 + $1.size }
        let result = await FileUtils.moveToTrash(items.map(\.url))
        isCleaning = false
        message = result.failed.isEmpty
            ? "\(result.moved) Einträge (\(FileUtils.format(freed))) in den Papierkorb verschoben."
            : "\(result.moved) verschoben, \(result.failed.count) konnten nicht verschoben werden (in Benutzung oder keine Rechte)."
        await scan()
    }
}

// MARK: - Große Dateien

enum LargeFileScanner {
    static func scan(minSize: Int64, olderThanDays: Int?) -> [CleanItem] {
        let fm = FileManager.default
        let home = FileUtils.home
        let skip = ["Library", ".Trash"].map { home.appendingPathComponent($0).path }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isPackageKey, .totalFileAllocatedSizeKey,
                                      .fileAllocatedSizeKey, .contentAccessDateKey, .contentModificationDateKey]
        guard let e = fm.enumerator(at: home, includingPropertiesForKeys: keys,
                                    options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                    errorHandler: { _, _ in true }) else { return [] }
        let cutoff = olderThanDays.map { Date().addingTimeInterval(-Double($0) * 86_400) }
        var result: [CleanItem] = []
        for case let url as URL in e {
            if skip.contains(where: { url.path == $0 }) { e.skipDescendants(); continue }
            guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let size: Int64
            if v.isPackage == true {
                size = FileUtils.allocatedSize(of: url)
            } else if v.isRegularFile == true {
                size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            } else { continue }
            guard size >= minSize else { continue }
            let used = [v.contentAccessDate, v.contentModificationDate].compactMap { $0 }.max()
            if let cutoff, let used, used > cutoff { continue }
            result.append(CleanItem(url: url, size: size, selected: false, date: used))
        }
        return result.sorted { $0.size > $1.size }
    }
}

// MARK: - Deinstallieren

struct InstalledApp: Identifiable, Hashable {
    var id: URL { url }
    let url: URL
    let name: String
    let bundleID: String
}

enum AppScanner {
    static func installedApps() -> [InstalledApp] {
        let dirs = [URL(fileURLWithPath: "/Applications"), FileUtils.home.appendingPathComponent("Applications")]
        var apps: [InstalledApp] = []
        func add(_ url: URL) {
            guard let b = Bundle(url: url), let id = b.bundleIdentifier, !id.hasPrefix("com.apple.") else { return }
            apps.append(InstalledApp(url: url, name: url.deletingPathExtension().lastPathComponent, bundleID: id))
        }
        for dir in dirs {
            for child in FileUtils.children(of: dir) {
                if child.pathExtension == "app" { add(child) }
                else if (try? child.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    // eine Ebene tiefer, z. B. "/Applications/Adobe Photoshop/…app"
                    FileUtils.children(of: child).filter { $0.pathExtension == "app" }.forEach(add)
                }
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Die App selbst plus ihre Reste in ~/Library.
    static func files(for app: InstalledApp) -> [CleanItem] {
        var items = [CleanItem(url: app.url, size: FileUtils.allocatedSize(of: app.url))]
        let lib = FileUtils.home.appendingPathComponent("Library")
        let dirs = ["Application Support", "Caches", "Preferences", "Containers", "Group Containers",
                    "Saved Application State", "Logs", "HTTPStorages", "WebKit", "Cookies",
                    "LaunchAgents", "Application Scripts", "Preferences/ByHost"]
        let id = app.bundleID.lowercased()
        let name = app.name.lowercased()
        for dir in dirs {
            for child in FileUtils.children(of: lib.appendingPathComponent(dir)) {
                let full = child.lastPathComponent.lowercased()
                let base = child.deletingPathExtension().lastPathComponent.lowercased()
                let match = base == id || base.hasPrefix(id + ".") || full.hasPrefix(id + ".")
                    || full == name || base == name
                    || (dir == "Group Containers" && full.hasSuffix("." + id))
                if match, FileUtils.isSafeToDelete(child) {
                    items.append(CleanItem(url: child, size: FileUtils.allocatedSize(of: child)))
                }
            }
        }
        return items
    }
}

// MARK: - Autostart

struct LaunchItem: Identifiable {
    var id: URL { url }
    let url: URL
    let label: String
    let program: String
    let scope: String
    let isUser: Bool
    let disabled: Bool
}

enum LaunchScanner {
    static func scan() -> [LaunchItem] {
        let places: [(URL, String, Bool)] = [
            (FileUtils.home.appendingPathComponent("Library/LaunchAgents"), "Benutzer-Agenten", true),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), "System-Agenten", false),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), "System-Dienste", false),
        ]
        var items: [LaunchItem] = []
        for (dir, scope, user) in places {
            for f in FileUtils.children(of: dir) where f.pathExtension == "plist" {
                guard let data = try? Data(contentsOf: f),
                      let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
                else { continue }
                let label = dict["Label"] as? String ?? f.deletingPathExtension().lastPathComponent
                let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first ?? "–"
                items.append(LaunchItem(url: f, label: label, program: program, scope: scope,
                                        isUser: user, disabled: dict["Disabled"] as? Bool ?? false))
            }
        }
        return items.sorted { $0.label < $1.label }
    }
}
