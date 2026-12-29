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
    private func checkedStatus(flag: Bool, logs: CalibrationLog.Summary) async -> CalibrationStatus {
        let status = CalibrationStatus(
            source: CalibrationSource(readSignal: { flag }, readLogs: { logs })
        )
        await status.check()
        return status
    }

    @Test func startsUnchecked() {
        let status = CalibrationStatus()
        #expect(status.text == "Not checked yet")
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
        (false, true, true, .unsure(.onlyLogsAreOn)),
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
        let status = await checkedStatus(flag: flag, logs: Self.logs(gauging: gauging, override: override))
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
        let status = CalibrationStatus(
            source: CalibrationSource(readSignal: { flag }, readLogs: { throw LogsUnreadable() })
        )
        await status.check()
        #expect(status.result == expected)
        #expect(status.detail?.contains("admin account") == true)
    }

    /// The battery may already be full, so this shouldn't say that it's charging.
    @Test func describesOtherFullCharge() async {
        let status = await checkedStatus(flag: true, logs: Self.logs(gauging: false, override: true))
        #expect(status.text == "Charge limit overridden, not calibrating")
    }

    @Test func doesNotClaimCalibrationWhileReadingLogs() async {
        var resultWhileReading: Result?
        var status: CalibrationStatus?
        status = CalibrationStatus(source: CalibrationSource(
            readSignal: { true },
            readLogs: {
                resultWhileReading = status?.result
                return Self.calibrationLogs
            }
        ))
        await status?.check()
        #expect(resultWhileReading == .checking(flagIsOn: true))
        #expect(status?.result == .calibrating(since: Self.date))
    }

    @Test func lastCheckedIsTheTimeOfTheCheck() async throws {
        let before = Date.now
        let status = await checkedStatus(flag: false, logs: Self.logs(gauging: false, override: false))
        let lastChecked = try #require(status.lastChecked)
        #expect((before...Date.now).contains(lastChecked))
    }

    @Test func errorClearsEarlierResult() async {
        var flags: [Swift.Result<Bool, any Error>] = [
            .success(true), .failure(CalibrationSignal.Failure.unexpectedState(7)),
        ]
        let status = CalibrationStatus(source: CalibrationSource(
            readSignal: { try flags.removeFirst().get() }, readLogs: { Self.calibrationLogs }
        ))
        await status.check()
        #expect(status.result == .calibrating(since: Self.date))

        await status.check()
        #expect(status.text == "Couldn't check")
        #expect(status.detail == "macOS returned an unexpected value (7).")
        #expect(status.lastChecked == nil)
        #expect(status.symbolName == nil)
    }
}
