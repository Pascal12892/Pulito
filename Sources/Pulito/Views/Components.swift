import AppKit
import SwiftUI

/// Kopfbereich jeder Ansicht.
struct PageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.largeTitle.bold())
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
            actions
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }
}

/// Balken mit Titel und Wert, für CPU, RAM, Speicher.
struct StatBar: View {
    let title: String
    let icon: String
    let fraction: Double
    let detail: String

    var tint: Color {
        fraction > 0.9 ? .red : fraction > 0.75 ? .orange : .accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: icon).font(.callout.weight(.medium))
                Spacer()
                Text(detail).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: min(max(fraction, 0), 1)).tint(tint)
        }
    }
}

/// Zeile mit Datei-Symbol, Name, Pfad, Größe und Finder-Knopf.
struct FileRow: View {
    @Binding var item: CleanItem
    var showPath = true
    /// Ersetzt den angezeigten Ordnerpfad (z. B. „Google Drive/Projekte“ statt des echten Pfads).
    var displayPath: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $item.selected).labelsHidden()
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable().frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                if showPath {
                    Text(displayPath ?? item.url.deletingLastPathComponent().path.replacingOccurrences(of: FileUtils.home.path, with: "~"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            if let d = item.date {
                Text(d, format: .dateTime.day().month().year()).font(.caption).foregroundStyle(.secondary)
            }
            Text(FileUtils.format(item.size)).monospacedDigit().frame(minWidth: 70, alignment: .trailing)
            Button { FileUtils.revealInFinder(item.url) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless).help("Im Finder zeigen")
        }
        .padding(.vertical, 2)
    }
}

struct EmptyHint: View {
    let icon: String
    let text: String
    var body: some View {
        ContentUnavailableView(text, systemImage: icon)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
