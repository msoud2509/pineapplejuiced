import AppKit
import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct CalibrationStatusTests {
    @Test func startsUnchecked() {
        let status = CalibrationStatus()
        #expect(status.text == "Not checked yet")
        #expect(!status.isCalibrating)
        #expect(status.lastChecked == nil)
        #expect(status.symbolName == nil)
    }

    /// SwiftUI shows nothing for a misspelled symbol, so check that macOS has it.
    @Test(arguments: [true, false])
    func symbolExists(isCalibrating: Bool) throws {
        let status = CalibrationStatus()
        status.check { isCalibrating }
        let name = try #require(status.symbolName)
        #expect(
            NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil,
            "No SF Symbol named \(name)"
        )
    }

    @Test func eachResultHasItsOwnSymbol() {
        let status = CalibrationStatus()
        status.check { true }
        let calibrating = status.symbolName
        status.check { false }
        #expect(status.symbolName != calibrating)
    }

    @Test func lastCheckedIsTheTimeOfTheCheck() throws {
        let status = CalibrationStatus()
        let before = Date.now
        status.check { false }
        let lastChecked = try #require(status.lastChecked)
        #expect((before...Date.now).contains(lastChecked))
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
        #expect(status.symbolName == nil)
    }
}
