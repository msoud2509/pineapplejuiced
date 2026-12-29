import AppKit
import OSLog
import UserNotifications

/// Asks to allow notifications at startup, unless they are already allowed.
@MainActor
enum NotificationPermission {
    private static let skipsReminderKey = "skipsNotificationReminder"

    private static let logger = Logger(
        subsystem: "io.github.msoud2509.pineapplejuiced", category: "NotificationPermission"
    )

    static func request(from center: UNUserNotificationCenter) async {
        // macOS only shows its own prompt once. After that, only the user can turn them on.
        guard await center.notificationSettings().authorizationStatus != .denied else {
            if !UserDefaults.standard.bool(forKey: skipsReminderKey) {
                await showReminder()
            }
            return
        }
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Couldn't ask to send notifications: \(error, privacy: .public)")
        }
    }

    private static func showReminder() async {
        await withCheckedContinuation { continuation in
            // Showing the alert directly from a task would pause background checks until it closes.
            RunLoop.main.perform {
                MainActor.assumeIsolated { runReminder() }
                continuation.resume()
            }
        }
    }

    private static func runReminder() {
        let alert = NSAlert()
        alert.messageText = "Notifications are off"
        alert.informativeText =
            "Allow them in System Settings to be notified when a battery calibration starts and ends."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Not Now")
        alert.showsSuppressionButton = true

        NSApp.activate()
        let response = alert.runModal()
        if alert.suppressionButton?.state == .on {
            UserDefaults.standard.set(true, forKey: skipsReminderKey)
        }
        if response == .alertFirstButtonReturn, let settingsURL {
            NSWorkspace.shared.open(settingsURL)
        }
    }

    private static var settingsURL: URL? {
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id="
            + (Bundle.main.bundleIdentifier ?? ""))
    }
}
