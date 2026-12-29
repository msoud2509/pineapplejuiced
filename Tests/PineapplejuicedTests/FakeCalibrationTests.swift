import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct FakeCalibrationTests {
    @Test(.timeLimit(.minutes(1))) func startsThenEndsOnceTheStartIsSent() async {
        var sent: [CalibrationNotification.Kind] = []
        let monitor = FakeCalibration(delay: .milliseconds(10)) { sent.append($0.kind) }.start()
        let status = monitor.status
        var changes = status.source.flagChanges().makeAsyncIterator()

        await status.check()
        #expect(status.result == .notCalibrating(.agrees))

        await changes.next()
        #expect(await !status.confirmResult())
        await status.check()
        #expect(status.isCalibrating)
        await monitor.notifier.update(for: status.result)

        await changes.next()
        #expect(await !status.confirmResult())
        await status.check()
        #expect(status.result == .notCalibrating(.agrees))
        await monitor.notifier.update(for: status.result)
        #expect(sent == [.started, .ended])
    }
}
