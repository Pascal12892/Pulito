import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Farben und Texte für einen Bereich.
struct ModuleTheme {
    let deep: Color        // dunkle Grundfarbe
    let base: Color        // mittlere Farbe des Verlaufs
    let glow: Color        // Leuchten hinter dem Emblem und am Knopf
    let title: String
    let subtitle: String
    let features: [(icon: String, text: String)]
    let action: String     // Beschriftung des runden Knopfs

    static func of(_ item: SidebarItem) -> ModuleTheme {
        switch item {
        case .overview:
            ModuleTheme(deep: Color(hex: 0x14123A), base: Color(hex: 0x3B2C86), glow: Color(hex: 0xF5B92E),
                        title: "Rundum-Check",
                        subtitle: "Ein Klick für alles: Pulito prüft Müll, Schutz, Leistung und Updates auf einmal.",
                        features: [("trash", "Systemmüll finden"), ("shield.lefthalf.filled", "Sicherheit prüfen"),
                                   ("speedometer", "Leistung messen"), ("arrow.down.app", "Updates suchen")],
                        action: "Prüfen")
        case .junk:
            ModuleTheme(deep: Color(hex: 0x062E1E), base: Color(hex: 0x11764A), glow: Color(hex: 0x6EF0A4),
                        title: "Systemmüll",
                        subtitle: "Caches, Protokolle und Entwickler-Reste aufspüren und Platz schaffen.",
                        features: [("internaldrive", "Benutzer-Caches"), ("doc.text", "Protokolldateien"),
                                   ("hammer", "Xcode- und Entwickler-Reste"), ("envelope", "Mail-Anhänge und Installer")],
                        action: "Prüfen")
        case .protection:
            ModuleTheme(deep: Color(hex: 0x33061C), base: Color(hex: 0x8E1748), glow: Color(hex: 0xFF6FA5),
                        title: "Schutz",
                        subtitle: "Sicherheitseinstellungen prüfen und Schadsoftware, verdächtige Dienste und veränderte Apps finden.",
                        features: [("lock.shield", "Sicherheitseinstellungen"), ("ant", "Bekannte Adware und Malware"),
                                   ("gearshape.2", "Verdächtige Hintergrunddienste"), ("signature", "App-Signaturen")],
                        action: "Scannen")
        case .performance:
            ModuleTheme(deep: Color(hex: 0x3A1400), base: Color(hex: 0xB04A0C), glow: Color(hex: 0xFFB35C),
                        title: "Leistung",
                        subtitle: "Herausfinden, was deinen Mac bremst – und mit Wartungsaufgaben gegensteuern.",
                        features: [("memorychip", "Speicherdruck und Auslagerung"), ("thermometer.medium", "Temperatur und Laufzeit"),
                                   ("chart.bar", "Größte Verbraucher"), ("wrench.and.screwdriver", "Wartungsaufgaben")],
                        action: "Scannen")
        case .speed:
            ModuleTheme(deep: Color(hex: 0x2A0730), base: Color(hex: 0x9C2398), glow: Color(hex: 0xFF8BF0),
                        title: "Internet",
                        subtitle: "Wie schnell ist deine Verbindung wirklich? Gemessen über Apple-Server, direkt in macOS.",
                        features: [("arrow.down", "Download und Upload"), ("timer", "Latenz und Reaktionsfähigkeit"),
                                   ("wifi", "WLAN-Signal"), ("clock.arrow.circlepath", "Verlauf deiner Messungen")],
                        action: "Starten")
        case .uninstall:
            ModuleTheme(deep: Color(hex: 0x170F45), base: Color(hex: 0x4A30B5), glow: Color(hex: 0xA48BFF),
                        title: "Deinstallieren",
                        subtitle: "Apps restlos entfernen – samt Einstellungen, Caches und Containern in der Library.",
                        features: [("xmark.app", "App mit allen Resten"), ("folder", "Einstellungen und Container"),
                                   ("trash", "Alles landet im Papierkorb")],
                        action: "Öffnen")
        case .updates:
            ModuleTheme(deep: Color(hex: 0x061B45), base: Color(hex: 0x1A55C4), glow: Color(hex: 0x6FB8FF),
                        title: "Updates",
                        subtitle: "Neue Versionen deiner Apps finden – App Store, Hersteller-Feeds, GitHub und Homebrew.",
                        features: [("bag", "App Store"), ("dot.radiowaves.up.forward", "Update-Feeds der Hersteller"),
                                   ("shippingbox", "GitHub und Homebrew"), ("arrow.triangle.2.circlepath", "Selbst-Updater erkennen")],
                        action: "Suchen")
        case .large:
            ModuleTheme(deep: Color(hex: 0x032E30), base: Color(hex: 0x0E7F7A), glow: Color(hex: 0x6CF2E4),
                        title: "Große Dateien",
                        subtitle: "Platzfresser in deinem Benutzerordner finden – auch solche, die du lange nicht benutzt hast.",
                        features: [("doc.on.doc", "Dateien ab 100 MB bis 5 GB"), ("clock", "Nach letzter Nutzung filtern"),
                                   ("magnifyingglass", "Im Finder zeigen")],
                        action: "Suchen")
        case .cloud:
            ModuleTheme(deep: Color(hex: 0x05254A), base: Color(hex: 0x1373B8), glow: Color(hex: 0x8FD6FF),
                        title: "Cloud",
                        subtitle: "Platz schaffen, ohne etwas aus der Cloud zu löschen: lokale Kopien entfernen.",
                        features: [("icloud", "iCloud Drive"), ("externaldrive.connected.to.line.below", "Google Drive, OneDrive, Dropbox"),
                                   ("icloud.and.arrow.up", "Download entfernen, Datei bleibt online")],
                        action: "Prüfen")
        case .startup:
            ModuleTheme(deep: Color(hex: 0x10161F), base: Color(hex: 0x3A4A5E), glow: Color(hex: 0xB8C7DA),
                        title: "Autostart",
                        subtitle: "Sehen, was beim Anmelden und im Hintergrund mitläuft.",
                        features: [("person", "Benutzer-Agenten"), ("gearshape.2", "System-Dienste"),
                                   ("power", "Anmeldeobjekte")],
                        action: "Anzeigen")
        }
    }
}

/// Verlauf mit Leuchten – der Hintergrund des ganzen Fensters.
struct ThemeBackground: View {
    let theme: ModuleTheme
    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.deep, theme.base, theme.deep.opacity(0.95)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [theme.glow.opacity(0.35), .clear], center: UnitPoint(x: 0.42, y: 0.5),
                           startRadius: 10, endRadius: 520)
            RadialGradient(colors: [theme.base.opacity(0.9), .clear], center: .bottomTrailing,
                           startRadius: 0, endRadius: 700)
                .blendMode(.screen).opacity(0.5)
        }
    }
}

/// Großes Glas-Emblem mit Symbol.
struct GlassEmblem: View {
    let symbol: String
    let theme: ModuleTheme
    var size: CGFloat = 250
    @State private var float = false

    var body: some View {
        ZStack {
            // Leuchten
            Circle().fill(theme.glow.opacity(0.45)).frame(width: size * 0.9).blur(radius: 60)
            // Glaskörper
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [theme.glow.opacity(0.55), theme.base.opacity(0.65), theme.deep.opacity(0.8)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.05), .white.opacity(0.35)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                )
                .overlay(alignment: .top) {
                    // Glanzlicht oben
                    Capsule().fill(.white.opacity(0.22)).frame(width: size * 0.62, height: size * 0.16)
                        .blur(radius: 8).offset(y: size * 0.08)
                }
                .rotationEffect(.degrees(-6))
                .shadow(color: theme.deep.opacity(0.7), radius: 30, y: 24)
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
                .shadow(color: theme.glow.opacity(0.9), radius: 18)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 6)
        }
        .offset(y: float ? -6 : 6)
        .onAppear {
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { float = true }
        }
    }
}

/// Großer runder Knopf unten auf den Startseiten.
struct ScanButton: View {
    let title: String
    let theme: ModuleTheme
    let busy: Bool
    var diameter: CGFloat = 112
    let action: () -> Void
    @State private var hover = false
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(theme.glow.opacity(0.35)).frame(width: diameter * 1.34).blur(radius: 30)
                    .scaleEffect(pulse ? 1.08 : 0.92)
                Circle()
                    .fill(LinearGradient(colors: [theme.glow.opacity(0.95), theme.base], startPoint: .top, endPoint: .bottom))
                    .frame(width: diameter, height: diameter)
                    .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 2))
                    .shadow(color: theme.glow.opacity(0.6), radius: hover ? 26 : 16)
                if busy {
                    SpinnerRing()
                } else {
                    Text(title).font(.system(size: diameter > 100 ? 20 : 16, weight: .semibold)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).padding(.horizontal, 8)
                        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                }
            }
            .scaleEffect(hover && !busy ? 1.05 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!busy)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .onAppear { withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

/// Drehender Ring im runden Knopf, solange ein Scan läuft.
private struct SpinnerRing: View {
    @State private var spin = false
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: 4)
            Circle().trim(from: 0, to: 0.28)
                .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(spin ? 360 : 0))
        }
        .frame(width: 54, height: 54)
        .onAppear { withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spin = true } }
    }
}

/// Startseite eines Bereichs: Emblem, Titel, Stichpunkte, runder Knopf.
struct HeroView: View {
    let item: SidebarItem
    let busy: Bool
    let progress: String?
    let action: () -> Void

    var body: some View {
        let theme = ModuleTheme.of(item)
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            HStack(spacing: 56) {
                GlassEmblem(symbol: item.icon, theme: theme)
                    .frame(width: 300, height: 300)
                VStack(alignment: .leading, spacing: 18) {
                    Text(theme.title).font(.system(size: 46, weight: .light)).foregroundStyle(.white)
                    Text(theme.subtitle).font(.title3).foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(theme.features, id: \.text) { f in
                            HStack(spacing: 12) {
                                Image(systemName: f.icon).font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(LinearGradient(colors: [theme.glow.opacity(0.9), theme.base],
                                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.35)))
                                Text(f.text).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                            }
                        }
                    }
                    .padding(.top, 6)
                }
                .frame(maxWidth: 380, alignment: .leading)
            }
            Spacer(minLength: 20)
            VStack(spacing: 10) {
                ScanButton(title: theme.action, theme: theme, busy: busy, action: action)
                Text(progress ?? " ").font(.callout).foregroundStyle(.white.opacity(0.75)).frame(height: 18)
            }
            .padding(.bottom, 26)
        }
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
