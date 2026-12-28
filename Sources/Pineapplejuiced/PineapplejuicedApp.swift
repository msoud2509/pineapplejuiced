import SwiftUI

@main
struct PineapplejuicedApp: App {
    private let status = CalibrationStatus()

    var body: some Scene {
        MenuBarExtra {
            PopupContent(status: status)
        } label: {
            Image(nsImage: .pineapple)
        }
        .menuBarExtraStyle(.window)
    }
}
