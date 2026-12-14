import Sparkle
import SwiftUI

@MainActor
final class MarkdownUpdateController: ObservableObject {
    @Published private(set) var canCheck = false
    private let controller: SPUStandardUpdaterController
    private var availability: NSKeyValueObservation?

    init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        availability = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, change in
            guard let available = change.newValue else { return }
            Task { @MainActor in self?.canCheck = available }
        }
    }

    func check() {
        guard controller.updater.canCheckForUpdates else { return }
        controller.checkForUpdates(nil)
    }
}
