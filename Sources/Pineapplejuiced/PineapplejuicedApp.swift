import Observation
import SwiftUI

@MainActor
@Observable
final class CalibrationStatus {
    private(set) var text = "Not checked yet"
    private(set) var isCalibrating = false
    private(set) var lastChecked: Date?

    func check(readSignal: () throws -> Bool = { try CalibrationSignal.isCalibrating() }) {
        do { 
            isCalibrating = try readSignal()
            text = isCalibrating ? "Mac is currently calibrating" : "Not calibrating"
            lastChecked = .now
        } catch {
            text = "Couldn't check: \(error)"
            isCalibrating = false
            lastChecked = nil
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
            HStack {
                if status.isCalibrating {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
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

            HStack {
                Button("Check Calibration") { status.check() }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding()
        .frame(width: 380)
    }
}

private func lastCheckedText(_ date: Date, now: Date) -> String {
    guard now.timeIntervalSince(date) >= 60 else { return "just now" }
    let formatter = RelativeDateTimeFormatter()
    return formatter.localizedString(for: date, relativeTo: now)
}
