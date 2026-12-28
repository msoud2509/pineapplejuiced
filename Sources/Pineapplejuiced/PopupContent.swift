import SwiftUI

/// Menu bar view for the application
struct PopupContent: View {
    let status: CalibrationStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatusSection(status: status)
            HStack {
                Button("Check Calibration") {
                    Task { await status.check() }
                }
                .disabled(status.isChecking)
                Spacer()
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

                Spacer()

                if let lastChecked = status.lastChecked {
                    TimelineView(.periodic(from: lastChecked, by: 60)) { context in
                        Text("Checked \(lastCheckedText(lastChecked, now: context.date))")
                            .font(.caption)
                            .italic()
                            .foregroundStyle(.secondary)
                    }
                }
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

func lastCheckedText(_ date: Date, now: Date) -> String {
    guard now.timeIntervalSince(date) >= 60 else { return "just now" }
    let formatter = RelativeDateTimeFormatter()
    return formatter.localizedString(for: date, relativeTo: now)
}
