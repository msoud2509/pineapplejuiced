import Foundation
import Testing
@testable import Pineapplejuiced

@MainActor
@Suite final class CalibrationNotifierTests {
    typealias Result = CalibrationStatus.Result

    private struct NotAllowed: Error {}

    private let test = TestDefaults()
    private var sent: [CalibrationNotification] = []
    private var isAllowed = true
    /// Sends to a list instead of the Mac.
    private lazy var notifier = makeNotifier()

    /// A new one has only what was saved, as if the app was reopened.
    private func makeNotifier() -> CalibrationNotifier {
        CalibrationNotifier(defaults: test.defaults) { @MainActor [unowned self] notification in
            guard isAllowed else { throw NotAllowed() }
            sent.append(notification)
        }
    }

    private func update(_ results: Result..., lastStart: Date? = nil) async {
        for result in results { await notifier.update(for: result, lastStart: lastStart) }
    }

    @Test(arguments: [
        .notCalibrating(.agrees), .notCalibrating(.inconclusive), .notCalibrating(.unreadable),
        .otherFullCharge,
    ] as [Result])
    func notifiesOfStartAndEndOnce(end: Result) async {
        await update(end, .calibrating(since: nil), .calibrating(since: nil), end, end)
        #expect(sent == [.started(since: nil), .ended])
    }

    @Test(arguments: [
        .notChecked, .checking(flagIsOn: false), .unsure(.onlyFlagIsOn), .unsure(.onlyLogsAreOn),
        .failed("error"),
    ] as [Result])
    func unclearResultChangesNothing(result: Result) async {
        await update(result, .calibrating(since: nil), result, .calibrating(since: nil))
        #expect(sent == [.started(since: nil)])
    }

    @Test func startIsRetriedUntilSent() async {
        isAllowed = false
        await update(.calibrating(since: nil))
        isAllowed = true
        await update(.calibrating(since: nil), .calibrating(since: nil))
        #expect(sent == [.started(since: nil)])
    }

    @Test func endIsNotSentIfTheStartWasNot() async {
        isAllowed = false
        await update(.calibrating(since: nil))
        isAllowed = true
        await update(.notCalibrating(.agrees))
        #expect(sent.isEmpty)
    }

    @Test func missedCalibrationIsSentOnceEvenAfterReopening() async {
        let start = Date.now - 60 * 60
        await update(.notCalibrating(.agrees), .notCalibrating(.agrees), lastStart: start)
        notifier = makeNotifier()
        await update(.notCalibrating(.agrees), lastStart: start)
        #expect(sent == [.missed(start: start)])

        let next = Date.now + 60
        await update(.notCalibrating(.agrees), lastStart: next)
        #expect(sent == [.missed(start: start), .missed(start: next)])
    }

    @Test func calibrationThatWasNotifiedIsNotMissed() async {
        let start = Date.now - 60 * 60
        await update(.calibrating(since: start), .notCalibrating(.agrees), lastStart: start)
        notifier = makeNotifier()
        await update(.notCalibrating(.agrees), lastStart: start)
        #expect(sent == [.started(since: start), .ended])
    }

    @Test func missedCalibrationIsRetriedUntilSent() async {
        let start = Date.now - 60 * 60
        isAllowed = false
        await update(.notCalibrating(.agrees), lastStart: start)
        isAllowed = true
        await update(.notCalibrating(.agrees), lastStart: start)
        #expect(sent == [.missed(start: start)])
    }
}
