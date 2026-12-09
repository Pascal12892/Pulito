import Combine
import Foundation
import Observation
import Sparkle

/// Automatische Updates über Sparkle, wie beim Organizer.
/// Die Update-Liste (`appcast.xml`) liegt im GitHub-Repository; jedes Update ist mit einem EdDSA-Schlüssel signiert.
@MainActor
@Observable
final class UpdateService {
    static let shared = UpdateService()

    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    @ObservationIgnored private var cancellable: AnyCancellable?
    private(set) var canCheckForUpdates = false

    private init() {
        // Ohne Feed-URL (z. B. bei `swift run`) keinen Updater starten.
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else {
            controller = nil
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        cancellable = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.canCheckForUpdates = value }
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
}
