import AppKit
import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct CalibrationStatusTests {
    typealias Result = CalibrationStatus.Result

    private nonisolated static let date = Date(timeIntervalSinceReferenceDate: 0)

    private struct LogsUnreadable: Error {}

    /// A made-up flag and logs that can change between checks, so tests never touch the real ones.
    @MainActor
    private final class FakeSource {
        var readSignal: () throws -> Bool = { false }
        var readLogs: (_ since: Date) async throws -> CalibrationLog.Summary = { _ in idleLogs }
    }

    private let fake = FakeSource()
    private let test = TestDefaults()
    private let history: CalibrationHistory
    private let status: CalibrationStatus

    init() {
        history = CalibrationHistory(defaults: test.defaults)
        let source = CalibrationSource(
            readSignal: { [fake] in try fake.readSignal() },
            readLogs: { [fake] in try await fake.readLogs($0) }
        )
        status = CalibrationStatus(source: source, history: history, retryDelay: .zero)
    }

    /// Made-up logs with these latest values, where nil means nothing was logged.
    private nonisolated static func logs(gauging: Bool?, override: Bool?) -> CalibrationLog.Summary {
        typealias Entry = CalibrationLog.Entry
        return CalibrationLog.Summary([
            gauging.map { Entry(date: date, source: .gauging, isOn: $0) },
            override.map { Entry(date: date, source: .override, isOn: $0) },
        ].compactMap(\.self))
    }

    private nonisolated static let calibrationLogs = logs(gauging: true, override: true)

    private func check(flag: Bool, logs: CalibrationLog.Summary) async {
        fake.readSignal = { flag }
        fake.readLogs = { _ in logs }
        await status.check()
    }

    @Test func startsUnchecked() {
        #expect(status.text == "Not checked yet")
        #expect(!status.isCalibrating)
        #expect(status.lastChecked == nil)
        #expect(status.symbolName == nil)
    }

    /// Calibrating needs the flag on and battery gauging asking for it.
    @Test(arguments: [
        // Flag, gauging, override
        (true, true, true, .calibrating(since: date)),
        (true, false, true, .otherFullCharge),
        (true, nil, true, .unsure(.nothingLogged)),
        (true, true, false, .unsure(.onlyFlagIsOn)),
        (true, false, false, .unsure(.onlyFlagIsOn)),
        (true, nil, nil, .unsure(.nothingLogged)),
        (false, false, false, .notCalibrating(.agrees)),
        (false, nil, nil, .notCalibrating(.inconclusive)),
        (false, true, true, .maybeCalibrating),
        (false, nil, true, .unsure(.onlyLogsAreOn)),
        (false, false, true, .unsure(.onlyLogsAreOn)),
        // The override changed before the logs that were searched
        (true, true, nil, .calibrating(since: nil)),
        (true, false, nil, .otherFullCharge),
        (false, false, nil, .notCalibrating(.agrees)),
        (false, true, nil, .notCalibrating(.inconclusive)),
    ] as [(Bool, Bool?, Bool?, Result)])
    func combinesFlagAndLogs(
        flag: Bool, gauging: Bool?, override: Bool?, expected: Result
    ) async throws {
        await check(flag: flag, logs: Self.logs(gauging: gauging, override: override))
        #expect(status.result == expected)
        #expect(status.detail != nil)

        // SwiftUI shows nothing for a misspelled symbol, so check that macOS has it.
        let name = try #require(status.symbolName)
        #expect(
            NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil,
            "No SF Symbol named \(name)"
        )
    }

    @Test(arguments: [
        (true, .unsure(.logsUnreadable)),
        (false, .notCalibrating(.unreadable)),
    ] as [(Bool, Result)])
    func unreadableLogsNeverConfirmCalibration(flag: Bool, expected: Result) async {
        fake.readSignal = { flag }
        fake.readLogs = { _ in throw LogsUnreadable() }
        await status.check()
        #expect(status.result == expected)
        #expect(status.detail?.contains("admin account") == true)
    }

    /// The battery may already be full, so this shouldn't say that it's charging.
    @Test func describesOtherFullCharge() async {
        await check(flag: true, logs: Self.logs(gauging: false, override: true))
        #expect(status.text == "Charge limit overridden, not calibrating")
    }

    @Test func doesNotClaimCalibrationWhileReadingLogs() async {
        fake.readSignal = { true }
        fake.readLogs = { [status] _ in
            #expect(status.result == .checking(flagIsOn: true))
            #expect(!status.isCalibrating)
            return Self.calibrationLogs
        }
        await status.check()
        #expect(status.isCalibrating)
    }

    /// Calibration starting mid-check should not end as "unsure".
    @Test func disagreementIsCheckedAgain() async {
        var flags = [false, true]
        fake.readSignal = { flags.removeFirst() }
        fake.readLogs = { _ in Self.calibrationLogs }
        await status.check()
        #expect(status.result == .calibrating(since: Self.date))
    }

    /// The flag changing during a check shouldn't be missed.
    @Test func checkDuringACheckRunsAfterIt() async {
        var flags = [false, true]
        var logs = [Self.logs(gauging: false, override: false), Self.calibrationLogs]
        fake.readSignal = { flags.removeFirst() }
        fake.readLogs = { [status] _ in
            if logs.count == 2 { await status.check() }
            return logs.removeFirst()
        }
        await status.check()
        #expect(status.isCalibrating)
        #expect(flags.isEmpty)
    }

    private nonisolated static let idleLogs = logs(gauging: false, override: false)
    private nonisolated static let otherLogs = logs(gauging: false, override: true)

    @Test(arguments: [
        // First flag and logs, then new flag, gauging, override, and whether the result still holds
        (false, idleLogs, false, nil, nil, true),
        (false, idleLogs, false, false, nil, true),
        (false, idleLogs, true, nil, nil, false),
        (false, idleLogs, false, true, true, false), // the flag is broken
        // Inconclusive until the logs have an answer
        (false, logs(gauging: nil, override: nil), false, nil, nil, true),
        (false, logs(gauging: nil, override: nil), false, false, nil, false),
        (false, logs(gauging: nil, override: nil), false, nil, false, false),
        (true, calibrationLogs, true, nil, nil, true),
        (true, calibrationLogs, true, true, nil, true),
        (true, calibrationLogs, false, nil, nil, false),
        (true, calibrationLogs, true, false, nil, false),
        (true, calibrationLogs, true, nil, false, false),
        (true, otherLogs, true, false, nil, true),
        (true, otherLogs, true, true, nil, false),
        // Unsure, so always worth a full check
        (true, logs(gauging: nil, override: nil), true, nil, nil, false),
    ] as [(Bool, CalibrationLog.Summary, Bool, Bool?, Bool?, Bool)])
    func confirmsResultFromNewLogs(
        firstFlag: Bool, firstLogs: CalibrationLog.Summary,
        flag: Bool, gauging: Bool?, override: Bool?, holds: Bool
    ) async throws {
        await check(flag: firstFlag, logs: firstLogs)
        let result = status.result
        let firstChecked = try #require(status.lastChecked)

        fake.readSignal = { flag }
        fake.readLogs = { since in
            #expect(since < firstChecked)
            return Self.logs(gauging: gauging, override: override)
        }
        #expect(await status.confirmResult() == holds)
        #expect(status.result == result)
    }

    @Test func cannotConfirmWithoutAResultOrLogs() async {
        #expect(await !status.confirmResult())
        await check(flag: false, logs: Self.idleLogs)
        fake.readLogs = { _ in throw LogsUnreadable() }
        #expect(await !status.confirmResult())
    }

    /// Once the logs work again, "couldn't be read" shouldn't stay.
    @Test func unreadableLogsNeedAFullCheck() async {
        fake.readLogs = { _ in throw LogsUnreadable() }
        await status.check()
        fake.readLogs = { _ in Self.idleLogs }
        #expect(await !status.confirmResult())
    }

    @Test func lastCheckedIsTheTimeOfTheCheck() async throws {
        let before = Date.now
        await check(flag: false, logs: Self.logs(gauging: false, override: false))
        let lastChecked = try #require(status.lastChecked)
        #expect((before...Date.now).contains(lastChecked))
    }

    @Test func errorClearsEarlierResult() async {
        await check(flag: true, logs: Self.calibrationLogs)
        fake.readSignal = { throw CalibrationSignal.Failure.unexpectedState(7) }
        await status.check()
        #expect(status.text == "Couldn't check")
        #expect(status.detail == "macOS returned an unexpected value (7).")
        #expect(!status.isCalibrating)
        #expect(status.lastChecked == nil)
        #expect(status.symbolName == nil)
    }

    /// The latest logs look the same as before, so only the entries in between show it.
    @Test func quickCheckSavesACalibrationItMissed() async {
        await check(flag: false, logs: Self.idleLogs)
        fake.readLogs = { _ in
            CalibrationLog.Summary([
                .init(date: Self.date + 100, source: .gauging, isOn: true),
                .init(date: Self.date + 101, source: .override, isOn: true),
                .init(date: Self.date + 200, source: .gauging, isOn: false),
                .init(date: Self.date + 201, source: .override, isOn: false),
            ])
        }
        #expect(await status.confirmResult())
        #expect(history.calibrations.map(\.start) == [Self.date + 101])
        #expect(history.calibrations.map(\.end) == [.logged(Self.date + 201)])
    }

    @Test func newCalibrationNeedsAFullCheck() async {
        await check(flag: true, logs: Self.calibrationLogs)
        fake.readLogs = { _ in
            CalibrationLog.Summary([
                .init(date: Self.date + 200, source: .gauging, isOn: false),
                .init(date: Self.date + 201, source: .override, isOn: false),
                .init(date: Self.date + 300, source: .gauging, isOn: true),
                .init(date: Self.date + 301, source: .override, isOn: true),
            ])
        }
        #expect(await !status.confirmResult())
        #expect(history.calibrations.map(\.start) == [Self.date, Self.date + 301])
    }

    /// The latest logs still say it's calibrating, but the saved one is over.
    @Test func savedEndNeedsAFullCheck() async {
        await check(flag: true, logs: Self.calibrationLogs)
        fake.readLogs = { _ in
            CalibrationLog.Summary([
                .init(date: Self.date + 200, source: .gauging, isOn: false),
                .init(date: Self.date + 200_000, source: .gauging, isOn: true),
            ])
        }
        #expect(await !status.confirmResult())
    }

    @Test func failedReadIsSearchedAgain() async {
        fake.readLogs = { _ in throw LogsUnreadable() }
        await status.check()
        #expect(history.lastRead == nil)
        await check(flag: false, logs: Self.idleLogs)
        let lastRead = history.lastRead
        #expect(lastRead != nil)
        fake.readLogs = { _ in throw LogsUnreadable() }
        await status.check()
        #expect(history.lastRead == lastRead)
    }

    @Test(arguments: [
        // Days since the last read, and how many days to search
        (nil, 7), (0, 3), (2, 3), (5, 5), (30, 7),
    ] as [(Double?, Double)])
    func searchesSinceTheLastRead(daysAgo: Double?, days: Double) {
        let day: TimeInterval = 24 * 60 * 60
        let start = CalibrationStatus.searchStart(
            lastRead: daysAgo.map { Self.date - $0 * day }, now: Self.date
        )
        #expect(abs(start.timeIntervalSince(Self.date - days * day)) <= 60)
    }

    /// Otherwise the quick check would skip the days that the failed one was meant to search.
    @Test func quickCheckDoesNotHideAFailedRead() async throws {
        let day: TimeInterval = 24 * 60 * 60
        let lastRead = Date.now - 6 * day
        history.add([], readAt: lastRead)
        fake.readLogs = { _ in throw LogsUnreadable() }
        await status.check()

        fake.readLogs = { _ in Self.idleLogs }
        #expect(await !status.confirmResult())
        #expect(history.lastRead == lastRead)

        var searched: Date?
        fake.readLogs = { searched = $0; return Self.idleLogs }
        await status.check()
        #expect(try #require(searched) < lastRead)
    }
}
