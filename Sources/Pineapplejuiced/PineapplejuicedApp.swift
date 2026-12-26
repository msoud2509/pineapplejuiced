import Observation
import SwiftUI

@MainActor
@Observable
final class CalibrationStatus {
    private(set) var text = "Not checked yet"

    func check() {
        do {
            text = try CalibrationSignal.isCalibrating() ? "Calibrating" : "Not calibrating"
        } catch {
            text = "Couldn't check: \(error)"
        }
    }
}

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

struct PopupContent: View {
    let status: CalibrationStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(status.text)
                .font(.headline)

            HStack {
                Button("Check Calibration") { status.check() }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding()
        .frame(width: 260)
    }
}
