import AppKit
import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct CalibrationStatusTests {
    typealias Result = CalibrationStatus.Result

    private nonisolated static let date = Date(timeIntervalSinceReferenceDate: 0)

    private struct LogsUnreadable: Error {}

    /// Made-up logs with these latest values, where nil means nothing was logged.
    private nonisolated static func logs(gauging: Bool?, override: Bool?) -> CalibrationLog.Summary {
        typealias Entry = CalibrationLog.Entry
        return CalibrationLog.Summary([
            gauging.map { Entry(date: date, source: .gauging, isOn: $0) },
            override.map { Entry(date: date, source: .override, isOn: $0) },
        ].compactMap(\.self))
    }

    private nonisolated static let calibrationLogs = logs(gauging: true, override: true)

    /// Checks with a made-up flag and logs, so tests never touch the real ones.
    private func check(
        _ status: CalibrationStatus, flag: Bool, logs: CalibrationLog.Summary
    ) async {
        await status.check(retryDelay: .zero, readSignal: { flag }, readLogs: { logs })
    }

    @Test func startsUnchecked() {
        let status = CalibrationStatus()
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
        let status = CalibrationStatus()
        await check(status, flag: flag, logs: Self.logs(gauging: gauging, override: override))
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
        let status = CalibrationStatus()
        await status.check(readSignal: { flag }, readLogs: { throw LogsUnreadable() })
        #expect(status.result == expected)
        #expect(status.detail?.contains("admin account") == true)
    }

    /// The battery may already be full, so this shouldn't say that it's charging.
    @Test func describesOtherFullCharge() async {
        let status = CalibrationStatus()
        await check(status, flag: true, logs: Self.logs(gauging: false, override: true))
        #expect(status.text == "Charge limit overridden, not calibrating")
    }

    @Test func doesNotClaimCalibrationWhileReadingLogs() async {
        let status = CalibrationStatus()
        await status.check(
            readSignal: { true },
            readLogs: {
                #expect(status.result == .checking(flagIsOn: true))
                #expect(!status.isCalibrating)
                return Self.calibrationLogs
            }
        )
        #expect(status.isCalibrating)
    }

    /// Calibration starting mid-check should not end as "unsure".
    @Test func disagreementIsCheckedAgain() async {
        let status = CalibrationStatus()
        var flags = [false, true]
        await status.check(
            retryDelay: .zero,
            readSignal: { flags.removeFirst() },
            readLogs: { Self.calibrationLogs }
        )
        #expect(status.result == .calibrating(since: Self.date))
    }

    /// The flag changing during a check shouldn't be missed.
    @Test func checkDuringACheckRunsAfterIt() async {
        let status = CalibrationStatus()
        var flags = [false, true]
        var logs = [Self.logs(gauging: false, override: false), Self.calibrationLogs]
        await status.check(
            readSignal: { flags.removeFirst() },
            readLogs: {
                if logs.count == 2 { await status.check() }
                return logs.removeFirst()
            }
        )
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
        let status = CalibrationStatus()
        await check(status, flag: firstFlag, logs: firstLogs)
        let result = status.result
        let firstChecked = try #require(status.lastChecked)

        let confirmed = await status.confirmResult(
            readSignal: { flag },
            readLogs: { since in
                #expect(since < firstChecked)
                return Self.logs(gauging: gauging, override: override)
            }
        )
        #expect(confirmed == holds)
        #expect(status.result == result)
    }

    @Test func cannotConfirmWithoutAResultOrLogs() async {
        let status = CalibrationStatus()
        #expect(await !status.confirmResult(readSignal: { false }, readLogs: { _ in Self.idleLogs }))
        await check(status, flag: false, logs: Self.idleLogs)
        #expect(
            await !status.confirmResult(readSignal: { false }, readLogs: { _ in throw LogsUnreadable() })
        )
    }

    /// Once the logs work again, "couldn't be read" shouldn't stay.
    @Test func unreadableLogsNeedAFullCheck() async {
        let status = CalibrationStatus()
        await status.check(readSignal: { false }, readLogs: { throw LogsUnreadable() })
        #expect(await !status.confirmResult(readSignal: { false }, readLogs: { _ in Self.idleLogs }))
    }

    @Test func lastCheckedIsTheTimeOfTheCheck() async throws {
        let status = CalibrationStatus()
        let before = Date.now
        await check(status, flag: false, logs: Self.logs(gauging: false, override: false))
        let lastChecked = try #require(status.lastChecked)
        #expect((before...Date.now).contains(lastChecked))
    }

    @Test func errorClearsEarlierResult() async {
        let status = CalibrationStatus()
        await check(status, flag: true, logs: Self.calibrationLogs)
        await status.check(
            readSignal: { throw CalibrationSignal.Failure.unexpectedState(7) },
            readLogs: { Self.calibrationLogs }
        )
        #expect(status.text == "Couldn't check")
        #expect(status.detail == "macOS returned an unexpected value (7).")
        #expect(!status.isCalibrating)
        #expect(status.lastChecked == nil)
        #expect(status.symbolName == nil)
    }
}
