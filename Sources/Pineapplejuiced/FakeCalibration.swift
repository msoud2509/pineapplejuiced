#if DEBUG
import Foundation

/// Fakes a calibration that ends once its start was notified, to see the real notifications.
/// Only debug builds have this. See the README for how to run it.
@MainActor
enum FakeCalibration {
    static var isRequested: Bool { CommandLine.arguments.contains("--fake-calibration") }

    static func makeMonitor(
        interval: Duration = .seconds(5),
        defaults: UserDefaults = .standard,
        send: @escaping (CalibrationNotification) async throws -> Void = CalibrationNotifier.sendToMac
    ) -> CalibrationMonitor {
        let start = Date.now
        var isOn = true
        let source = CalibrationSource(
            readSignal: { isOn },
            readLogs: {
                CalibrationLog.Summary(CalibrationLog.Entry.Source.allCases.map {
                    CalibrationLog.Entry(date: start, source: $0, isOn: isOn)
                })
            }
        )
        let notifier = CalibrationNotifier(defaults: defaults) { notification in
            try await send(notification)
            // Waiting for this leaves time to answer the permission prompt.
            isOn = false
        }
        return CalibrationMonitor(
            status: CalibrationStatus(source: source), notifier: notifier, interval: interval
        )
    }
}
#endif
