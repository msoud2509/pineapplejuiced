import SwiftUI

@main
struct PineapplejuicedApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    private let status: CalibrationStatus

    init() {
        let monitor = Self.makeMonitor()
        status = monitor.status
        Task { await monitor.run() }
    }

    private static func makeMonitor() -> CalibrationMonitor {
        #if DEBUG
        if FakeCalibration.isRequested { return FakeCalibration().start() }
        #endif
        return CalibrationMonitor(status: CalibrationStatus())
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
