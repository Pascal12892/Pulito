import AppKit
import SwiftUI

/// Kopfbereich jeder Ergebnisseite.
struct PageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 34, weight: .light)).foregroundStyle(.white)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.callout).foregroundStyle(.white.opacity(0.75)).lineLimit(2)
                }
            }
            Spacer(minLength: 16)
            HStack(spacing: 8) { actions }
                .buttonStyle(GlassButtonStyle())
        }
        .padding(.horizontal, 28)
        .padding(.top, 34)
        .padding(.bottom, 16)
    }
}

/// Halbdurchsichtiger Kapsel-Knopf für die Kopfzeilen.
struct GlassButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.white.opacity(configuration.isPressed ? 0.3 : 0.16), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Capsule())
    }
}

/// Glas-Karte mit optionaler Überschrift.
struct GlassSection<Content: View, Trailing: View>: View {
    let title: String?
    var icon: String? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if title != nil || !(Trailing.self == EmptyView.self) {
                HStack(spacing: 8) {
                    if let icon { Image(systemName: icon).foregroundStyle(.white.opacity(0.8)) }
                    if let title { Text(title).font(.headline).foregroundStyle(.white) }
                    Spacer()
                    trailing
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 8)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .padding(.top, title == nil ? 10 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

extension GlassSection where Trailing == EmptyView {
    init(title: String?, icon: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.trailing = EmptyView()
        self.content = content()
    }
}

/// Feine Trennlinie zwischen Zeilen in Glas-Karten.
struct RowDivider: View {
    var body: some View { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
}

/// Großer runder Aktionsknopf unten auf Ergebnisseiten.
struct ActionDock: View {
    let item: SidebarItem
    let title: String
    let caption: String
    let enabled: Bool
    var busy = false
    let action: () -> Void

    var body: some View {
        let theme = ModuleTheme.of(item)
        VStack(spacing: 6) {
            ScanButton(title: title, theme: theme, busy: busy, diameter: 96, action: action)
                .opacity(enabled || busy ? 1 : 0.45)
                .allowsHitTesting(enabled && !busy)
            Text(caption).font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.85)).frame(height: 18)
        }
        .padding(.top, 34)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [.clear, theme.deep.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        )
    }
}

/// Rahmen für Ergebnisseiten: Kopfzeile, scrollbare Karten, optional der runde Knopf unten.
struct ResultPage<Header: View, Content: View, Dock: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content
    @ViewBuilder var dock: Dock

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) { content }
                        .padding(.horizontal, 28)
                        .padding(.top, 4)
                        .padding(.bottom, Dock.self == EmptyView.self ? 28 : 170)
                }
                dock
            }
        }
    }
}

extension ResultPage where Dock == EmptyView {
    init(@ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.header = header()
        self.content = content()
        self.dock = EmptyView()
    }
}

/// Hinweiszeile in Erfolgsfarbe.
struct MessageBanner: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(.callout.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Symbol in einem kleinen Farbquadrat, passend zum Bereich.
struct IconChip: View {
    let symbol: String
    let item: SidebarItem
    var size: CGFloat = 30
    var body: some View {
        let theme = ModuleTheme.of(item)
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [theme.glow.opacity(0.9), theme.base], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

/// Balken mit Titel und Wert, für CPU, RAM, Speicher.
struct StatBar: View {
    let title: String
    let icon: String
    let fraction: Double
    let detail: String

    var tint: Color {
        fraction > 0.9 ? Color(hex: 0xFF6B6B) : fraction > 0.75 ? Color(hex: 0xFFB35C) : .white.opacity(0.85)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(title, systemImage: icon).font(.callout.weight(.medium)).foregroundStyle(.white)
                Spacer()
                Text(detail).font(.callout.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(tint).frame(width: max(4, g.size.width * min(max(fraction, 0), 1)))
                }
            }
            .frame(height: 6)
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
            Toggle("", isOn: $item.selected).labelsHidden().toggleStyle(.checkbox)
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable().frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).foregroundStyle(.white).lineLimit(1).truncationMode(.middle)
                if showPath {
                    Text(displayPath ?? item.url.deletingLastPathComponent().path.replacingOccurrences(of: FileUtils.home.path, with: "~"))
                        .font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            if let d = item.date {
                Text(d, format: .dateTime.day().month().year()).font(.caption).foregroundStyle(.white.opacity(0.6))
            }
            Text(FileUtils.format(item.size)).monospacedDigit().foregroundStyle(.white).frame(minWidth: 72, alignment: .trailing)
            Button { FileUtils.revealInFinder(item.url) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless).foregroundStyle(.white.opacity(0.7)).help("Im Finder zeigen")
        }
        .padding(.vertical, 6)
    }
}

struct EmptyHint: View {
    let icon: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 36)).foregroundStyle(.white.opacity(0.6))
            Text(text).font(.headline).foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
