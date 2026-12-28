import SwiftUI

@main
struct PineapplejuicedApp: App {
    private let status: CalibrationStatus

    init() {
        let status = CalibrationStatus()
        self.status = status
        Task { await CalibrationMonitor(status: status).run() }
    }

    var body: some Scene {
        MenuBarExtra {
            PopupContent(status: status)
        } label: {
            Image(nsImage: .pineapple)
        }
        .menuBarExtraStyle(.window)
    }
}
