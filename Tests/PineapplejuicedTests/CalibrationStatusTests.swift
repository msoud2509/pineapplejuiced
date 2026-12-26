import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct CalibrationStatusTests {
    @Test func startsUnchecked() {
        let status = CalibrationStatus()
        #expect(status.text == "Not checked yet")
        #expect(!status.isCalibrating)
        #expect(status.lastChecked == nil)
    }

    @Test(arguments: [(true, "Mac is currently calibrating"), (false, "Not calibrating")])
    func showsResult(isCalibrating: Bool, expectedText: String) {
        let status = CalibrationStatus()
        status.check { isCalibrating }
        #expect(status.text == expectedText)
        #expect(status.isCalibrating == isCalibrating)
        #expect(status.lastChecked != nil)
    }

    @Test func errorClearsEarlierResult() {
        let status = CalibrationStatus()
        status.check { true }
        status.check { throw CalibrationSignal.Failure.unexpectedState(7) }
        #expect(status.text.hasPrefix("Couldn't check"))
        #expect(!status.isCalibrating)
        #expect(status.lastChecked == nil)
    }
}
