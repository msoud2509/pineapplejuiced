import Foundation
import Testing
@testable import Pineapplejuiced

@Suite struct CalibrationNotificationTests {
    @Test func startSaysWhenItStartedIfKnown() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let time = start.formatted(.dateTime.month().day().hour().minute())
        #expect(CalibrationNotification.started(since: start).body.contains(time))
        #expect(!CalibrationNotification.started(since: nil).body.contains("since"))
        #expect(CalibrationNotification.missed(start: start).body.contains(time))
    }
}
