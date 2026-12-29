import SwiftUI

@main
struct PineapplejuicedApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    private let monitor: CalibrationMonitor
    private let updater = AppUpdater()

    init() {
        let monitor = Self.makeMonitor()
        self.monitor = monitor
        Task { await monitor.run() }
    }

    private static func makeMonitor() -> CalibrationMonitor {
        #if DEBUG
        if FakeCalibration.isRequested { return FakeCalibration.makeMonitor() }
        #endif
        return CalibrationMonitor(status: CalibrationStatus(), notifier: CalibrationNotifier())
    }

    var body: some Scene {
        @Bindable var icon = appDelegate.icon
        // Without `isInserted`, macOS quits the app when its icon is removed from the menu bar.
        MenuBarExtra(isInserted: $icon.isShown) {
            PopupContent(monitor: monitor, icon: icon, updater: updater)
        } label: {
            Image(nsImage: .pineapple)
        }
        .menuBarExtraStyle(.window)
    }
}
