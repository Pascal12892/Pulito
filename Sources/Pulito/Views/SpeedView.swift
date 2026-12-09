import SwiftUI

struct SpeedView: View {
    let store = SpeedStore.shared

    var body: some View {
        ResultPage {
            PageHeader(title: "Internet", subtitle: subtitle) {
                ReportButton(sections: [.speed]).disabled(store.isRunning)
            }
        } content: {
            if let e = store.error {
                Label(e, systemImage: "wifi.exclamationmark")
                    .foregroundStyle(.white).padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xC0392B).opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if let r = store.last {
                // Große Anzeigen
                HStack(spacing: 16) {
                    SpeedGauge(title: "Download", icon: "arrow.down", value: r.download, running: store.isRunning)
                    SpeedGauge(title: "Upload", icon: "arrow.up", value: r.upload, running: store.isRunning)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                    Tile(icon: "timer", title: "Latenz (Leerlauf)", value: String(format: "%.0f ms", r.latency),
                         note: r.latency < 30 ? "sehr gut" : r.latency < 60 ? "gut" : r.latency < 100 ? "mäßig" : "hoch")
                    Tile(icon: "waveform.path.ecg", title: "Reaktionsfähigkeit", value: String(format: "%.0f RPM", r.responsiveness),
                         note: "\(r.responsivenessLabel) – wie flott die Leitung unter Last bleibt")
                    Tile(icon: r.connection == "WLAN" ? "wifi" : "cable.connector", title: "Verbindung", value: r.connection,
                         note: wifiNote(r))
                    Tile(icon: "checkmark.seal", title: "Bewertung", value: r.verdict,
                         note: "gemessen \(r.date.formatted(date: .omitted, time: .shortened)) über Apple-Server")
                }

                GlassSection(title: "Reicht für …", icon: "list.bullet") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], alignment: .leading, spacing: 10) {
                        ForEach(r.uses, id: \.1) { icon, text, ok in
                            HStack(spacing: 10) {
                                Image(systemName: icon).frame(width: 22).foregroundStyle(.white.opacity(0.8))
                                Text(text).foregroundStyle(.white)
                                Spacer()
                                Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle")
                                    .foregroundStyle(ok ? Color(hex: 0x7CF0AE) : .white.opacity(0.4))
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if r.responsiveness < 300 {
                    GlassSection(title: "Tipp", icon: "lightbulb") {
                        Text("Die Reaktionsfähigkeit ist niedrig: Sobald viel geladen wird, reagiert die Leitung träge (Ruckler in Videocalls, Verzögerung beim Gaming). Oft hilft ein Router mit „Smart Queue“/SQM oder L4S, ein LAN-Kabel statt WLAN oder weniger gleichzeitige Downloads.")
                            .foregroundStyle(.white.opacity(0.8)).padding(.vertical, 4)
                    }
                }

                if store.history.count > 1 {
                    GlassSection(title: "Verlauf", icon: "clock.arrow.circlepath") {
                        let maxDL = store.history.map(\.download).max() ?? 1
                        ForEach(store.history) { h in
                            HStack(spacing: 12) {
                                Text(h.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.7)).frame(width: 130, alignment: .leading)
                                GeometryReader { g in
                                    Capsule().fill(.white.opacity(0.75)).frame(width: max(4, g.size.width * h.download / maxDL))
                                }
                                .frame(height: 8)
                                Text(String(format: "↓ %.0f  ↑ %.0f Mbit/s", h.download, h.upload))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.white).frame(width: 150, alignment: .trailing)
                                Text(String(format: "%.0f ms", h.latency))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.7)).frame(width: 50, alignment: .trailing)
                            }
                            .padding(.vertical, 5)
                        }
                    }
                }

                Text("Gemessen mit dem in macOS eingebauten Werkzeug „networkQuality“ über Apple-Server. Die Messung dauert etwa 15–30 Sekunden und lastet die Leitung in dieser Zeit voll aus.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        } dock: {
            ActionDock(item: .speed, title: store.isRunning ? "" : "Erneut\nmessen",
                       caption: store.isRunning ? "Messe Download und Upload …" : "dauert etwa 20 Sekunden",
                       enabled: !store.isRunning, busy: store.isRunning) {
                Task { await store.run() }
            }
        }
    }

    private var subtitle: String {
        guard let r = store.last else { return "" }
        return String(format: "↓ %.0f Mbit/s  ·  ↑ %.0f Mbit/s  ·  %.0f ms", r.download, r.upload, r.latency)
    }

    private func wifiNote(_ r: SpeedResult) -> String {
        guard let rssi = r.wifiRSSI else { return "Schnittstelle \(r.interface)" }
        var text = "Signal \(r.signalLabel ?? "") (\(rssi) dBm)"
        if let rate = r.wifiRate, rate > 0 { text += String(format: " · %.0f Mbit/s zum Router", rate) }
        return text
    }
}

/// Runde Anzeige für Download bzw. Upload (logarithmische Skala bis 1 Gbit/s).
private struct SpeedGauge: View {
    let title: String
    let icon: String
    let value: Double
    let running: Bool

    var fraction: Double { min(1, max(0.02, log10(max(value, 1)) / 3)) }

    var body: some View {
        let theme = ModuleTheme.of(.speed)
        VStack(spacing: 10) {
            ZStack {
                Circle().trim(from: 0.12, to: 0.88).stroke(.white.opacity(0.15), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(90))
                Circle().trim(from: 0.12, to: 0.12 + 0.76 * fraction)
                    .stroke(LinearGradient(colors: [theme.glow, .white], startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .shadow(color: theme.glow.opacity(0.7), radius: 10)
                    .opacity(running ? 0.4 : 1)
                VStack(spacing: 2) {
                    Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(.white.opacity(0.8))
                    Text(String(format: value >= 100 ? "%.0f" : "%.1f", value))
                        .font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                    Text("Mbit/s").font(.callout).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(width: 200, height: 200)
            Text(title).font(.headline).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}

private struct Tile: View {
    let icon: String
    let title: String
    let value: String
    let note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            IconChip(symbol: icon, item: .speed, size: 30)
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.75))
            Text(value).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(note).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }
}
