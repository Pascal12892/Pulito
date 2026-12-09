import CoreWLAN
import Foundation
import Observation

/// Ergebnis einer Messung mit dem in macOS eingebauten `networkQuality` (Apple-Server).
struct SpeedResult: Codable, Identifiable, Sendable {
    var id: Date { date }
    let date: Date
    let download: Double       // Mbit/s
    let upload: Double         // Mbit/s
    let responsiveness: Double // RPM (Round-trips per Minute unter Last)
    let latency: Double        // ms im Leerlauf
    let interface: String      // z. B. en0
    let connection: String     // „WLAN“ oder „Kabel / anderes“
    let server: String
    let wifiRSSI: Int?         // dBm
    let wifiRate: Double?      // Mbit/s Verbindungsrate zum Router

    var responsivenessLabel: String {
        switch responsiveness {
        case ..<300: "niedrig"
        case ..<1000: "mittel"
        default: "hoch"
        }
    }

    var verdict: String {
        switch download {
        case 100...: "Sehr schnell"
        case 25..<100: "Schnell"
        case 10..<25: "Ausreichend"
        default: "Langsam"
        }
    }

    var signalLabel: String? {
        guard let rssi = wifiRSSI else { return nil }
        switch rssi {
        case (-55)...: return "ausgezeichnet"
        case (-67)...: return "gut"
        case (-75)...: return "mäßig"
        default: return "schwach"
        }
    }

    /// Wofür die Verbindung reicht.
    var uses: [(String, String, Bool)] {
        [
            ("globe", "Surfen und E-Mail", download >= 2),
            ("play.rectangle", "HD-Video streamen", download >= 5),
            ("4k.tv", "4K-Video streamen", download >= 25),
            ("video", "Videocalls", download >= 3 && upload >= 3 && latency < 150),
            ("gamecontroller", "Online-Gaming", latency < 50 && responsiveness >= 300),
            ("arrow.down.circle", "Große Downloads", download >= 100),
            ("icloud.and.arrow.up", "Große Uploads / Backups", upload >= 50),
        ]
    }
}

enum SpeedTester {
    static func run() -> Result<SpeedResult, SpeedError> {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        p.arguments = ["-c"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return .failure(SpeedError(message: "networkQuality konnte nicht gestartet werden.")) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dl = json["dl_throughput"] as? Double, let ul = json["ul_throughput"] as? Double else {
            return .failure(SpeedError(message: "Keine Verbindung zum Messserver – bist du online?"))
        }
        let iface = json["interface_name"] as? String ?? "?"
        let wifi = CWWiFiClient.shared().interface()
        let isWifi = wifi?.interfaceName == iface
        let result = SpeedResult(
            date: Date(),
            download: dl / 1_000_000,
            upload: ul / 1_000_000,
            responsiveness: json["responsiveness"] as? Double ?? 0,
            latency: json["base_rtt"] as? Double ?? 0,
            interface: iface,
            connection: isWifi ? "WLAN" : "Kabel / anderes",
            server: json["test_endpoint"] as? String ?? "Apple",
            wifiRSSI: isWifi ? wifi?.rssiValue() : nil,
            wifiRate: isWifi ? wifi?.transmitRate() : nil)
        return .success(result)
    }
}

struct SpeedError: Error { let message: String }

@MainActor
@Observable
final class SpeedStore {
    static let shared = SpeedStore()
    private static let key = "speedtest.history"

    var history: [SpeedResult] = []
    var isRunning = false
    var startedAt: Date?
    var error: String?

    var last: SpeedResult? { history.first }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([SpeedResult].self, from: data) {
            history = saved
        }
    }

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        startedAt = Date()
        error = nil
        let result = await Task.detached { SpeedTester.run() }.value
        switch result {
        case .success(let r):
            history.insert(r, at: 0)
            history = Array(history.prefix(20))
            if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: Self.key) }
        case .failure(let e):
            error = e.message
        }
        isRunning = false
        startedAt = nil
    }
}
