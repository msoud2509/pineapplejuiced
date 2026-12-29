/// Checks for a calibration on startup and every few minutes, and notifies when one starts or ends.
@MainActor
struct CalibrationMonitor {
    let status: CalibrationStatus
    let notifier: CalibrationNotifier
    var interval: Duration = .seconds(5 * 60)

    /// Runs until cancelled.
    func run() async {
        // Runs alongside the checks, so the first one doesn't wait for an answer.
        async let permission: Void = notifier.requestPermission()
        while !Task.isCancelled {
            await check()
            // The suspending clock stops while the Mac is asleep.
            try? await Task.sleep(for: interval, tolerance: interval / 10, clock: .suspending)
        }
        await permission
    }

    func check() async {
        await status.check()
        await notifier.update(for: status.result, lastStart: status.lastStart)
    }
}
