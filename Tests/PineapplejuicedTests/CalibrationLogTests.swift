import Foundation
import Testing
@testable import Pineapplejuiced

@Suite struct CalibrationLogTests {
    typealias Entry = CalibrationLog.Entry

    private static func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private static func gauging(_ seconds: TimeInterval, _ isOn: Bool) -> Entry {
        Entry(date: at(seconds), source: .gauging, isOn: isOn)
    }

    private static func override(_ seconds: TimeInterval, _ isOn: Bool) -> Entry {
        Entry(date: at(seconds), source: .override, isOn: isOn)
    }

    /// If macOS rewords a message, calibrations would silently be missed.
    @Test(arguments: Entry.Source.allCases)
    func macOSStillLogsTheMessage(source: Entry.Source) throws {
        let powerd = URL(filePath: "/System/Library/CoreServices/powerd.bundle/powerd")
        let binary = try Data(contentsOf: powerd, options: .mappedIfSafe)
        // The zero byte before it means the message starts this way, not just contains it.
        #expect(source.messagePrefixes.contains { binary.range(of: Data("\0\($0)".utf8)) != nil })
    }

    @Test(arguments: Entry.Source.allCases, [("0", false), ("1", true)])
    func readsMessage(source: Entry.Source, value: (text: String, isOn: Bool)) throws {
        for prefix in source.messagePrefixes {
            let entry = try CalibrationLog.entry(message: prefix + value.text, date: Self.at(0))
            #expect(entry == Entry(date: Self.at(0), source: source, isOn: value.isOn))
        }
    }

    @Test func unexpectedMessageThrows() {
        let message = "chargeControl charge to full requested:7"
        #expect(throws: CalibrationLog.Failure.unexpectedMessage(message)) {
            try CalibrationLog.entry(message: message, date: .now)
        }
    }

    /// Each case lists the latest gauging and override values, then when calibration started.
    @Test(arguments: [
        ([], nil, nil, nil),
        // The order macOS logged on a real calibration
        ([gauging(0, false), gauging(1, true), override(2, true)], true, true, 2),
        (
            [gauging(1, true), override(2, true), gauging(8, false), override(9, false)],
            false, false, nil
        ),
        // Battery gauging repeats its request
        ([gauging(1, true), override(2, true), gauging(4, true)], true, true, 2),
        // Full charge that battery gauging didn't ask for
        ([gauging(0, false), override(2, true), gauging(5, false)], false, true, nil),
        ([override(2, true)], nil, true, nil),
        // Battery gauging asked, but the limit was never overridden
        ([override(0, false), gauging(1, true)], true, false, nil),
        // The override changed before the logs that were searched
        ([gauging(1, true), gauging(2, true)], true, nil, nil),
        ([gauging(1, false), gauging(2, false)], false, nil, nil),
        // Calibration takes over from another full charge
        ([override(1, true), gauging(4, true)], true, true, 4),
        // A second calibration has its own start
        (
            [gauging(1, true), override(2, true), gauging(3, false), override(3, false),
             gauging(6, true), override(7, true)],
            true, true, 7
        ),
    ] as [([Entry], Bool?, Bool?, TimeInterval?)])
    func summarizesEntries(
        entries: [Entry], isGauging: Bool?, isOverridden: Bool?, calibratingSince: TimeInterval?
    ) {
        let summary = CalibrationLog.Summary(entries)
        #expect(summary.isGauging == isGauging)
        #expect(summary.isOverridden == isOverridden)
        #expect(summary.calibratingSince == calibratingSince.map(Self.at))
    }

    @Test func remembersTheLastStartAfterItEnded() {
        let ended = [
            Self.gauging(1, true), Self.override(2, true),
            Self.gauging(8, false), Self.override(9, false),
        ]
        #expect(CalibrationLog.Summary(ended).lastStart == Self.at(2))
        // Without battery gauging asking for it, it wasn't a calibration.
        let otherFullCharge = [Self.gauging(1, false), Self.override(2, true), Self.override(9, false)]
        #expect(CalibrationLog.Summary(otherFullCharge).lastStart == nil)
    }
}
