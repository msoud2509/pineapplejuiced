import AppKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let icon = MenuBarIcon()

    func applicationDidFinishLaunching(_ notification: Notification) {
        CalibrationNotifier.center?.delegate = self
    }

    /// Opening the app while it's already running brings back a removed icon.
    func applicationShouldHandleReopen(
        _ sender: NSApplication, hasVisibleWindows: Bool
    ) -> Bool {
        icon.isShown = true
        return false
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Without this, macOS hides notifications while the app is active, such as with its popup open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
