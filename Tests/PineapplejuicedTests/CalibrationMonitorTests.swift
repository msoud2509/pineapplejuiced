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
}
