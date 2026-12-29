import Foundation
import Testing
@testable import Pineapplejuiced

/// Sends to a list instead of the Mac, and forgets what was sent after each test.
@MainActor
@Suite final class CalibrationNotifierTests {
    private struct NotAllowed: Error {}

    private nonisolated static let start = Date(timeIntervalSinceReferenceDate: 0)
    private nonisolated static let end = start + 8 * 60 * 60

    private let test = TestDefaults()
    private var sentNotifications: [CalibrationNotification] = []
    private var sent: [CalibrationNotification.Kind] { sentNotifications.map(\.kind) }
    private var isAllowed = true

    init() {
        // Anything found after the first read is news.
        history.add([], readAt: .now)
    }

    /// Loaded again each time, as if the app was reopened.
    private var history: CalibrationHistory { CalibrationHistory(defaults: test.defaults) }

    private func update(_ results: CalibrationStatus.Result...) async {
        for result in results {
            let history = history
            history.settle(result)
            await CalibrationNotifier(history: history) { [self] notification in
                guard isAllowed else { throw NotAllowed() }
                sentNotifications.append(notification)
            }.update(for: result)
        }
    }

    private nonisolated static func logs(_ date: Date, isOn: Bool) -> [CalibrationLog.Entry] {
        CalibrationLog.Entry.Source.allCases.map { .init(date: date, source: $0, isOn: isOn) }
    }

    @Test(arguments: [
        // End, last notification, result, expected notification
        (nil, nil, .calibrating(since: start), .started(since: start)),
        (nil, .maybeStarted, .calibrating(since: start), .started(since: start)),
        (nil, .started, .calibrating(since: start), nil),
        (nil, nil, .maybeCalibrating, .maybeStarted),
        (nil, .maybeStarted, .maybeCalibrating, nil),
        (nil, .started, .maybeCalibrating, nil),
        // Uncertain results say nothing
        (nil, nil, .unsure(.onlyFlagIsOn), nil),
        (nil, .started, .unsure(.onlyLogsAreOn), nil),
        (nil, .started, .failed("error"), nil),
        (.logged(end), .started, .checking(flagIsOn: false), nil),
        // The flag is off and gauging stopped, so only the "override off" log is missing
        (.notLogged(by: end), .started, .unsure(.onlyLogsAreOn), .ended),
        (.notLogged(by: end), nil, .unsure(.onlyLogsAreOn), .missed(start: start, end: nil)),
        (.logged(end), .started, .unsure(.onlyFlagIsOn), nil),
        (.logged(end), .started, .failed("error"), nil),
        (.logged(end), nil, .unsure(.onlyFlagIsOn), nil),
        (.logged(end), .started, .notCalibrating(.agrees), .ended),
        (.logged(end), .maybeStarted, .otherFullCharge, .ended),
        (.logged(end), .ended, .notCalibrating(.agrees), nil),
        (.logged(end), nil, .notCalibrating(.agrees), .missed(start: start, end: end)),
        (.notLogged(by: end), nil, .notCalibrating(.agrees), .missed(start: start, end: nil)),
    ] as [(
        Calibration.End?, CalibrationNotification.Kind?, CalibrationStatus.Result,
        CalibrationNotification?
    )])
    func notifiesOncePerChange(
        end: Calibration.End?, notified: CalibrationNotification.Kind?,
        result: CalibrationStatus.Result, expected: CalibrationNotification?
    ) {
        let calibration = Calibration(start: Self.start, seen: Self.start, end: end, notified: notified)
        #expect(CalibrationNotifier.notification(for: calibration, result: result) == expected)
    }

    @Test func missedCalibrationsAreSentOnce() async {
        let next = Self.end + 60 * 60
        let entries = Self.logs(Self.start, isOn: true) + Self.logs(Self.end, isOn: false)
            + Self.logs(next, isOn: true) + Self.logs(next + 60, isOn: false)
        for _ in 1...2 {
            history.add(entries, readAt: .now)
            await update(.notCalibrating(.agrees))
        }
        #expect(sentNotifications == [
            .missed(start: Self.start, end: Self.end), .missed(start: next, end: next + 60),
        ])
    }

    @Test func missedEndDoesNotHideTheNextStart() async {
        history.add(Self.logs(Self.start, isOn: true), readAt: .now)
        await update(.calibrating(since: Self.start))
        let next = Self.end + 60
        history.add(Self.logs(Self.end, isOn: false) + Self.logs(next, isOn: true), readAt: .now)
        await update(.calibrating(since: next))
        #expect(sentNotifications == [.started(since: Self.start), .ended, .started(since: next)])
    }

    @Test func unconfirmedEndIsSentOnceItIsClear() async {
        history.add(Self.logs(Self.start, isOn: true), readAt: .now)
        await update(.calibrating(since: Self.start))
        history.add(Self.logs(Self.end, isOn: false), readAt: .now)
        await update(.unsure(.onlyFlagIsOn), .failed("error"))
        #expect(sent == [.started])
        await update(.notCalibrating(.agrees))
        #expect(sent == [.started, .ended])
    }

    /// Otherwise the user would never hear that it's still running, or about its real end.
    @Test func resumeWhileSendingTheEndIsNotLost() async {
        let paused = Self.logs(Self.start, isOn: true)
            + [.init(date: Self.end, source: .gauging, isOn: false)]
        history.add(Self.logs(Self.start, isOn: true), readAt: .now)
        await update(.calibrating(since: Self.start))
        let reopened = history
        reopened.add(paused, readAt: .now)
        await CalibrationNotifier(history: reopened) { notification in
            #expect(notification == .ended)
            reopened.add(
                paused + [.init(date: Self.end + 60, source: .gauging, isOn: true)], readAt: .now
            )
        }.update(for: .otherFullCharge)
        #expect(reopened.calibrations.map(\.end) == [nil])
        #expect(reopened.calibrations.map(\.notified) == [nil])
    }

    /// The next calibration shows that the last one is over, whatever the result is now.
    @Test func newerCalibrationConfirmsTheLastEnd() async {
        history.add(Self.logs(Self.start, isOn: true), readAt: .now)
        await update(.calibrating(since: Self.start))
        history.add(
            Self.logs(Self.end, isOn: false) + Self.logs(Self.end + 60, isOn: true), readAt: .now
        )
        await update(.unsure(.onlyFlagIsOn))
        #expect(sent == [.started, .ended])
    }

    @Test func blockedMissedCalibrationIsNotRetried() async {
        isAllowed = false
        history.add(Self.logs(Self.start, isOn: true) + Self.logs(Self.end, isOn: false), readAt: .now)
        await update(.notCalibrating(.agrees))
        isAllowed = true
        await update(.notCalibrating(.agrees))
        #expect(sent.isEmpty)
    }

    @Test func notifiesOfStartAndEndOnce() async {
        await update(
            .notCalibrating(.agrees), .calibrating(since: nil), .calibrating(since: nil),
            .notCalibrating(.agrees), .notCalibrating(.agrees)
        )
        #expect(sent == [.started, .ended])
    }

    @Test(arguments: [
        (.calibrating(since: nil), .started),
        (.maybeCalibrating, .maybeStarted),
    ] as [(CalibrationStatus.Result, CalibrationNotification.Kind)])
    func startIsRetriedUntilSent(result: CalibrationStatus.Result, kind: CalibrationNotification.Kind) async {
        isAllowed = false
        await update(result, result, result)
        #expect(sent.isEmpty)
        isAllowed = true
        await update(result, result)
        #expect(sent == [kind])
    }

    @Test func startIsNotSentAfterItEnded() async {
        isAllowed = false
        await update(.calibrating(since: nil), .notCalibrating(.agrees))
        isAllowed = true
        await update(.notCalibrating(.agrees))
        #expect(sent.isEmpty)
    }

    /// An old "ended" shouldn't show up days later.
    @Test func blockedEndIsNotRetried() async {
        await update(.calibrating(since: nil))
        isAllowed = false
        await update(.notCalibrating(.agrees))
        isAllowed = true
        await update(.notCalibrating(.agrees))
        #expect(sent == [.started])
    }

    @Test func blockedEndDoesNotHideTheNextStart() async {
        await update(.calibrating(since: nil))
        isAllowed = false
        await update(.notCalibrating(.agrees))
        isAllowed = true
        await update(.calibrating(since: nil), .notCalibrating(.agrees))
        #expect(sent == [.started, .started, .ended])
    }

    /// With a broken flag, one failed log read shouldn't end and restart a calibration.
    @Test(arguments: [.unreadable, .inconclusive] as [CalibrationStatus.LogSupport])
    func onlyConfirmedEndIsSent(support: CalibrationStatus.LogSupport) async {
        await update(.maybeCalibrating, .notCalibrating(support), .maybeCalibrating)
        #expect(sent == [.maybeStarted])
        await update(.notCalibrating(support), .notCalibrating(.agrees))
        #expect(sent == [.maybeStarted, .ended])
    }
}
