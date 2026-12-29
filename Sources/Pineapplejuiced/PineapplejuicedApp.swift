import SwiftUI

@main
struct PineapplejuicedApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    private let status: CalibrationStatus

    init() {
        let status = CalibrationStatus()
        self.status = status
        Task { await CalibrationMonitor(status: status).run() }
    }

    var body: some Scene {
        @Bindable var icon = appDelegate.icon
        // Without `isInserted`, macOS quits the app when its icon is removed from the menu bar.
        MenuBarExtra(isInserted: $icon.isShown) {
            PopupContent(status: status, icon: icon)
        } label: {
            Image(nsImage: .pineapple)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let icon = MenuBarIcon()

    /// Opening the app while it's already running brings back a removed icon.
    func applicationShouldHandleReopen(
        _ sender: NSApplication, hasVisibleWindows: Bool
    ) -> Bool {
        icon.isShown = true
        return false
    }
}
