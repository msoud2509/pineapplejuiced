import AppKit
import Observation

/// Keeps the calibration status up to date in the background, and notifies when it changes.
///
/// Checks when macOS says the flag changed and when the Mac wakes. It also checks on a timer,
/// in case a macOS update breaks the flag.
@MainActor
struct CalibrationMonitor {
    let status: CalibrationStatus
    var notifier = CalibrationNotifier()

    /// How long to wait before the next timed check.
    static func interval(after result: CalibrationStatus.Result) -> Duration {
        switch result {
        case .notCalibrating, .otherFullCharge: .seconds(15 * 60)
        // Look for the end of a calibration, or for a clear answer.
        case .calibrating, .maybeCalibrating, .notChecked, .checking, .unsure, .failed: .seconds(5 * 60)
        }
    }

    /// Runs until cancelled.
    func run() async {
        let (triggers, trigger) = AsyncStream.makeStream(
            of: Void.self, bufferingPolicy: .bufferingNewest(1)
        )
        // Start listening before the first check, so no change is missed in between.
        let flagChanges = CalibrationSignal.changes()
        trigger.yield()

        async let flag: Void = {
            for await _ in flagChanges { trigger.yield() }
        }()
        async let wake: Void = {
            let wakes = NSWorkspace.shared.notificationCenter
                .notifications(named: NSWorkspace.didWakeNotification)
                .map { _ in }
            for await _ in wakes { trigger.yield() }
        }()
        async let notifications: Void = notifyOfChanges()

        var timer: Task<Void, any Error>?
        defer { timer?.cancel() }
        for await _ in triggers {
            if await !status.confirmResult() {
                await status.check()
            }
            timer?.cancel()
            let interval = Self.interval(after: status.result)
            timer = Task {
                try await Task.sleep(for: interval, tolerance: interval / 10)
                trigger.yield()
            }
        }
        _ = await (flag, wake, notifications)
    }

    private func notifyOfChanges() async {
        await notifier.requestPermission()
        for await result in Observations({ status.result }) {
            await notifier.update(for: result)
        }
    }
}
