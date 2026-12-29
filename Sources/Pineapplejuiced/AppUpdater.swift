import Foundation
import Observation
import Sparkle

/// Checks GitHub releases for a new version once a day, and installs it if the user agrees.
@MainActor
@Observable
final class AppUpdater: NSObject {
    /// Whether a daily check found an update that the user hasn't responded to yet.
    private(set) var hasUpdate = false

    @ObservationIgnored private var controller: SPUStandardUpdaterController?

    /// Returns nil without a feed and key to verify updates with, such as in debug builds.
    init?(bundle: Bundle = .main) {
        guard bundle.object(forInfoDictionaryKey: "SUFeedURL") != nil,
              bundle.object(forInfoDictionaryKey: "SUPublicEDKey") != nil
        else { return nil }
        super.init()
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self
        )
    }

    /// Shows the result in a window, or brings back the window of an update that was already found.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}

/// Sparkle opens the window behind other apps after a daily check, so the popup mentions it too.
extension AppUpdater: @MainActor SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        hasUpdate = true
    }

    func standardUserDriverWillFinishUpdateSession() {
        hasUpdate = false
    }
}
