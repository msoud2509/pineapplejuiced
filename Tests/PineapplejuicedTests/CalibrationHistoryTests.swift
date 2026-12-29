import Foundation
import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct CalibrationHistoryTests {
    typealias Entry = CalibrationLog.Entry

    private let test = TestDefaults()

    /// Loaded again each time, as if the app was reopened.
    private var history: CalibrationHistory { CalibrationHistory(defaults: test.defaults) }

    private nonisolated static func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private nonisolated static func gauging(_ seconds: TimeInterval, _ isOn: Bool) -> Entry {
        Entry(date: at(seconds), source: .gauging, isOn: isOn)
    }

    private nonisolated static func override(_ seconds: TimeInterval, _ isOn: Bool) -> Entry {
        Entry(date: at(seconds), source: .override, isOn: isOn)
    }

    private nonisolated static let start = [gauging(99, true), override(100, true)]
    private nonisolated static let end = [gauging(200, false), override(201, false)]

    private struct Period: Equatable {
        var start: Date?
        var end: Calibration.End?
    }

    private var periods: [Period] {
        history.calibrations.map { Period(start: $0.start, end: $0.end) }
    }

    @Test(arguments: [
        ([], []),
        (start, [Period(start: at(100))]),
        (start + end, [Period(start: at(100), end: .logged(at(201)))]),
        // The override can also turn off first
        (start + [override(200, false)], [Period(start: at(100), end: .logged(at(200)))]),
        // An override that battery gauging didn't ask for
        ([gauging(99, false), override(100, true), override(200, false)], []),
        // Taking over from another full charge
        ([override(50, true), gauging(99, true)], [Period(start: at(99))]),
        // Dec 24, 2026: the end was deleted, and a restart logged "off" a day later
        (
            start + [gauging(45_000, false), gauging(90_000, false), override(90_000, false)],
            [Period(start: at(100), end: .notLogged(by: at(45_000)))]
        ),
        // The next calibration has its own start, even if the last end is missing
        (
            start + [gauging(200, false), gauging(899, true), override(900, true)],
            [Period(start: at(100), end: .notLogged(by: at(200))), Period(start: at(900))]
        ),
        (
            start + end + [gauging(299, true), override(300, true)],
            [Period(start: at(100), end: .logged(at(201))), Period(start: at(300))]
        ),
    ] as [([Entry], [Period])])
    private func findsCalibrations(entries: [Entry], expected: [Period]) {
        history.add(entries, readAt: .now)
        #expect(periods == expected)
        // Overlapping searches read the same logs again.
        history.add(entries, readAt: .now)
        #expect(periods == expected)
    }

    @Test func laterLogsEndAnOngoingCalibration() {
        history.add(Self.start, readAt: .now)
        history.add(Self.end + [Self.gauging(299, true), Self.override(300, true)], readAt: .now)
        #expect(periods == [
            Period(start: Self.at(100), end: .logged(Self.at(201))), Period(start: Self.at(300)),
        ])
    }

    /// Macs lose logs over time, which shouldn't change what was saved.
    @Test func deletedLogsDoNotChangeSavedCalibration() {
        history.add(Self.start + Self.end, readAt: .now)
        history.add(Self.start + [Self.gauging(5000, false)], readAt: .now)
        history.add([], readAt: .now)
        #expect(periods == [Period(start: Self.at(100), end: .logged(Self.at(201)))])
    }

    @Test func settledResultEndsCalibrationWithoutLogs() {
        history.add(Self.start, readAt: .now)
        history.settle(.notCalibrating(.unreadable), at: Self.at(400))
        #expect(periods == [Period(start: Self.at(100))])
        history.settle(.notCalibrating(.agrees), at: Self.at(500))
        #expect(periods == [Period(start: Self.at(100), end: .notLogged(by: Self.at(500)))])
    }

    @Test func unknownStartIsFilledInLater() {
        history.settle(.calibrating(since: nil), at: Self.at(101))
        #expect(periods == [Period()])
        history.settle(.calibrating(since: Self.at(100)), at: Self.at(102))
        #expect(periods == [Period(start: Self.at(100))])
    }

    @Test func onlyCalibrationsBeforeTheFirstReadAreOldNews() {
        history.add(Self.start + Self.end, readAt: .now)
        history.add([
            Self.gauging(299, true), Self.override(300, true),
            Self.gauging(400, false), Self.override(400, false),
        ], readAt: .now)
        #expect(history.calibrations.map(\.notified) == [.ended, nil])
    }
}
