import SwiftUI

/// Menu bar view for the application
struct PopupContent: View {
    let monitor: CalibrationMonitor
    let icon: MenuBarIcon
    let updater: AppUpdater?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatusSection(status: monitor.status)
            HStack {
                Button("Check Now") {
                    Task { await monitor.check() }
                }
                .disabled(monitor.status.isChecking)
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
            if let updater {
                Divider()
                UpdateSection(updater: updater)
            }
        }
        .padding()
        .frame(width: 380)
    }
}

/// The installed version, and a button to update it
struct UpdateSection: View {
    let updater: AppUpdater

    var body: some View {
        HStack {
            Text("Version \(Self.version)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button(updater.hasUpdate ? "Update Available…" : "Check for Updates…") {
                updater.checkForUpdates()
            }
        }
    }

    private static let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
}

/// Whether the Mac is calibrating now
struct StatusSection: View {
    let status: CalibrationStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let symbolName = status.symbolName {
                    Image(systemName: symbolName)
                        .foregroundStyle(status.symbolColor)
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
}
