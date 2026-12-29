import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct CalibrationMonitorTests {
    typealias Result = CalibrationStatus.Result

    @Test(arguments: [
        (.notCalibrating(.agrees), 15),
        (.otherFullCharge, 15),
        (.calibrating(since: nil), 5),
        (.unsure(.onlyFlagIsOn), 5),
        (.failed("error"), 5),
    ] as [(Result, Int)])
    func checksMoreOftenUntilSettled(result: Result, minutes: Int) {
        #expect(CalibrationMonitor.interval(after: result) == .seconds(minutes * 60))
    }

    @Test(arguments: [
        // Result, last notification, expected notification
        (.calibrating(since: nil), nil, .started(since: nil)),
        (.calibrating(since: nil), .ended, .started(since: nil)),
        (.calibrating(since: nil), .maybeStarted, .started(since: nil)),
        (.calibrating(since: nil), .started, nil),
        (.maybeCalibrating, nil, .maybeStarted),
        (.maybeCalibrating, .ended, .maybeStarted),
        (.maybeCalibrating, .maybeStarted, nil),
        (.maybeCalibrating, .started, nil),
        (.notCalibrating(.agrees), .started, .ended),
        (.notCalibrating(.agrees), .maybeStarted, .ended),
        (.notCalibrating(.agrees), .ended, nil),
        (.notCalibrating(.agrees), nil, nil),
        (.otherFullCharge, .started, .ended),
        (.otherFullCharge, nil, nil),
        // Uncertain results say nothing
        (.notCalibrating(.unreadable), .maybeStarted, nil),
        (.notCalibrating(.unreadable), .started, nil),
        (.notCalibrating(.inconclusive), .maybeStarted, nil),
        (.notCalibrating(.inconclusive), .started, nil),
        (.checking(flagIsOn: false), .started, nil),
        (.unsure(.onlyLogsAreOn), .started, nil),
        (.unsure(.onlyLogsAreOn), nil, nil),
        (.unsure(.onlyFlagIsOn), nil, nil),
        (.failed("error"), .started, nil),
    ] as [(Result, CalibrationNotification.Kind?, CalibrationNotification?)])
    func notifiesOncePerChange(
        result: Result, last: CalibrationNotification.Kind?, expected: CalibrationNotification?
    ) {
        #expect(CalibrationNotifier.notification(for: result, last: last) == expected)
    }
}
