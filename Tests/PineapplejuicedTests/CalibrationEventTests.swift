import Foundation
import Testing
@testable import Pineapplejuiced

@Suite struct CalibrationEventTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test(arguments: [
        (0, "Battery calibration started"),
        (15 * 60 - 1, "Battery calibration started"),
        (15 * 60, "Battery calibration started earlier"),
        (8 * 60 * 60, "Battery calibration started earlier"),
    ] as [(TimeInterval, String)])
    func lateStartIsWordedAsEarlier(delay: TimeInterval, title: String) {
        let message = CalibrationEvent.started(since: Self.start)
            .message(sentAt: Self.start + delay)
        #expect(message.title == title)
    }

    @Test func lateStartSaysWhenItStarted() {
        let message = CalibrationEvent.started(since: Self.start)
            .message(sentAt: Self.start + CalibrationEvent.lateAfter)
        let time = Self.start.formatted(.dateTime.month().day().hour().minute())
        #expect(message.body.contains(time))
    }

    @Test func unknownStartIsNotCalledEarlier() {
        let message = CalibrationEvent.started(since: nil).message(sentAt: Self.start)
        #expect(message.title == "Battery calibration started")
    }
}
