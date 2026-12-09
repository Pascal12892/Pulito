import AppKit
import Foundation

/// Ein Eintrag, der gelöscht (in den Papierkorb verschoben) werden kann.
struct CleanItem: Identifiable, Hashable {
    var id: URL { url }
    let url: URL
    let size: Int64
    var selected: Bool = true
    var date: Date? = nil

    var name: String { url.lastPathComponent }
}

enum FileUtils {
    static var fm: FileManager { FileManager.default }
    static var home: URL { fm.homeDirectoryForCurrentUser }

    /// Pfade, die MacPutz niemals anfasst.
    private static let protectedPrefixes = [
        "/System", "/usr", "/bin", "/sbin", "/etc", "/private/var/db",
        "/Library/Apple", "/Library/Extensions",
    ]

    static func isSafeToDelete(_ url: URL) -> Bool {
        let p = url.standardizedFileURL.path
        if p == "/" || p == home.path || p == home.appendingPathComponent("Library").path { return false }
        let homeRoots = ["Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures", "Public", "Applications"]
        if homeRoots.contains(where: { p == home.appendingPathComponent($0).path }) { return false }
        return !protectedPrefixes.contains { p == $0 || p.hasPrefix($0 + "/") }
    }

    static func fileSize(_ url: URL) -> Int64 {
        let v = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey])
        guard v?.isRegularFile == true else { return 0 }
        return Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
    }

    /// Belegter Speicher einer Datei oder eines Ordners (rekursiv, ohne Symlinks zu folgen).
    static func allocatedSize(of url: URL) -> Int64 {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue { return fileSize(url) }
        var total: Int64 = 0
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { return 0 }
        for case let f as URL in e { total += fileSize(f) }
        return total
    }

    static func children(of url: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])) ?? []
    }

    static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Verschiebt Dateien in den Papierkorb. Nie endgültiges Löschen.
    /// Erst normal, bei fehlenden Rechten über Finder (mit Admin-Abfrage).
    @MainActor
    static func moveToTrash(_ urls: [URL]) async -> (moved: Int, failed: [URL]) {
        let safe = urls.filter(isSafeToDelete)
        let skipped = urls.filter { !isSafeToDelete($0) }
        let firstTry: [URL] = await Task.detached {
            var failed: [URL] = []
            for u in safe {
                do { try FileManager.default.trashItem(at: u, resultingItemURL: nil) }
                catch { failed.append(u) }
            }
            return failed
        }.value
        var stillFailed: [URL] = []
        if !firstTry.isEmpty {
            do {
                let done = try await NSWorkspace.shared.recycle(firstTry)
                stillFailed = firstTry.filter { done[$0] == nil }
            } catch {
                stillFailed = firstTry.filter { FileManager.default.fileExists(atPath: $0.path) }
            }
        }
        let failed = stillFailed + skipped
        return (urls.count - failed.count, failed)
    }
}
