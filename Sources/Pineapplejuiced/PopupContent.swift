import SwiftUI

/// Menu bar view for the application
struct PopupContent: View {
    let status: CalibrationStatus
    let icon: MenuBarIcon

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatusSection(status: status)
            HStack {
                Button("Check Now") {
                    Task { await status.check() }
                }
                .disabled(status.isChecking)
                Spacer()
                Button("Hide from Menu Bar") {
                    // Removing the icon doesn't close this popup, which is the key window.
                    NSApplication.shared.keyWindow?.close()
                    icon.isShown = false
                }
                    .help("Keeps checking in the background. Open PineappleJuiced again to bring the icon back.")
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding()
        .frame(width: 380)
    }
}

/// Whether the Mac is calibrating now
struct StatusSection: View {
    let status: CalibrationStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let symbolName = status.symbolName {
                    Image(systemName: symbolName)
                        .foregroundStyle(symbolColor)
                        // use lastChecked as a value to trigger the bounce effect when it changes
                        .symbolEffect(.bounce, value: status.lastChecked)
                        .accessibilityHidden(true)
                }
                Text(status.text)
                    .font(.headline)
            }

            if let detail = status.detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var symbolColor: Color {
        switch status.result {
        case .calibrating: .red
        case .checking(flagIsOn: true), .maybeCalibrating, .otherFullCharge, .unsure: .orange
        default: .secondary
        }
    }
}
