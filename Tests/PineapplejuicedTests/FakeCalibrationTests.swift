import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct FakeCalibrationTests {
    /// Runs the real monitor, so this also covers the startup check and the repeated ones.
    @Test(.timeLimit(.minutes(1))) func notifiesOfStartThenEnd() async {
        let (sent, sending) = AsyncStream.makeStream(of: CalibrationNotification.self)
        let test = TestDefaults()
        let monitor = FakeCalibration.makeMonitor(
            interval: .milliseconds(10), defaults: test.defaults
        ) { sending.yield($0) }
        let run = Task { await monitor.run() }
        defer { run.cancel() }

        var notifications = sent.makeAsyncIterator()
        #expect(await notifications.next()?.title == "Battery is calibrating")
        #expect(await notifications.next() == .ended)
        #expect(monitor.status.result == .notCalibrating(.agrees))
    }
}
