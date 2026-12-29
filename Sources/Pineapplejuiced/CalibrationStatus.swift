import Foundation
import Observation
import OSLog

/// Whether the Mac is calibrating battery now.
///
/// Uses both the flag and the logs to ensure the charge override is actually for battery calibration.
@MainActor
@Observable
final class CalibrationStatus {
    enum Result: Equatable {
        case notChecked
        /// The flag has been read, and the logs are being searched.
        case checking(flagIsOn: Bool)
        case notCalibrating(LogSupport)
        /// `since` is nil if it started before the logs that were searched.
        case calibrating(since: Date?)
        /// The logs show a calibration, but the flag is off. macOS may have changed the flag.
        case maybeCalibrating
        /// The limit is overridden, but not by battery gauging.
        case otherFullCharge
        case unsure(Doubt)
        case failed(String)
    }

    enum LogSupport: Equatable {
        case agrees
        case inconclusive
        case unreadable
    }

    enum Doubt: Equatable {
        case onlyFlagIsOn
        case onlyLogsAreOn
        case nothingLogged
        case logsUnreadable
    }

    /// The override is only logged when it changes, so look back far enough to find that
    /// longer than 24 hours to be safe
    static let logLookback: TimeInterval = 3 * 24 * 60 * 60 // 3 days

    private static let logger = Logger(
        subsystem: "io.github.msoud2509.pineapplejuiced", category: "CalibrationStatus"
    )

    let source: CalibrationSource
    private(set) var result = Result.notChecked
    private(set) var lastChecked: Date?
    /// Whether something asked for a check while one was already running.
    @ObservationIgnored private var needsAnotherCheck = false

    init(source: CalibrationSource = CalibrationSource()) {
        self.source = source
    }

    var isCalibrating: Bool {
        if case .calibrating = result { true } else { false }
    }

    var isChecking: Bool {
        if case .checking = result { true } else { false }
    }

    var text: String {
        switch result {
        case .notChecked: "Not checked yet"
        case .checking(flagIsOn: true): "Charge limit is overridden"
        case .checking(flagIsOn: false), .notCalibrating: "Not calibrating"
        case .calibrating: "Mac is currently calibrating"
        case .otherFullCharge: "Charge limit overridden, not calibrating"
        case .maybeCalibrating: "Mac may be calibrating"
        case .unsure: "Unsure if calibrating"
        case .failed: "Couldn't check"
        }
    }

    /// Explains the result, or nil if there is nothing to add.
    var detail: String? {
        switch result {
        case .notChecked: nil
        case .failed(let message): message
        case .checking(flagIsOn: true): "Checking logs for the reason…"
        case .checking(flagIsOn: false): "Comparing with logs…"
        case .notCalibrating(.agrees): "Flag and logs agree."
        case .notCalibrating(.inconclusive): "Based on the flag only. The logs didn't have an answer."
        case .notCalibrating(.unreadable):
            "Based on the flag only. The logs couldn't be read, which may need an admin account."
        case .calibrating(since: nil): "Logs confirm macOS started it to calibrate the battery."
        case .calibrating(let since?):
            "Since \(since.formatted(.dateTime.month().day().hour().minute())). "
                + "Logs confirm macOS started it to calibrate the battery."
        case .otherFullCharge:
            "macOS didn't log a calibration request for it."
        case .unsure(.onlyFlagIsOn): "The charge limit is overridden, but logs say it isn't."
        case .unsure(.onlyLogsAreOn): "Logs say the charge limit is overridden, but the flag is off."
        case .maybeCalibrating:
            "Logs say macOS is calibrating the battery, but the flag is off."
        case .unsure(.nothingLogged): "The charge limit is overridden, but no reason was logged."
        case .unsure(.logsUnreadable):
            "The charge limit is overridden, but the logs that say why couldn't be read. "
                + "This may need an admin account."
        }
    }

    /// The SF Symbol to show, or nil if there is no result yet.
    var symbolName: String? {
        switch result {
        case .notChecked, .failed: nil
        case .checking(flagIsOn: false), .notCalibrating: "zzz"
        case .calibrating: "exclamationmark.triangle.fill"
        case .otherFullCharge: "bolt.fill"
        case .checking(flagIsOn: true), .maybeCalibrating, .unsure: "questionmark.circle.fill"
        }
    }

    /// Reads the flag right away, then searches the logs for the reason, which takes a few seconds.
    func check() async {
        await check(
            readSignal: source.readSignal,
            readLogs: { try await source.readLogs(.now - Self.logLookback) }
        )
    }

    func check(
        retryDelay: Duration = .seconds(2),
        readSignal: @MainActor () throws -> Bool,
        readLogs: @MainActor () async throws -> CalibrationLog.Summary
    ) async {
        guard !isChecking else {
            // The running check may have already read what just changed.
            needsAnotherCheck = true
            return
        }
        repeat {
            needsAnotherCheck = false
            await runCheck(retryDelay: retryDelay, readSignal: readSignal, readLogs: readLogs)
        } while needsAnotherCheck
    }

    /// Quickly checks that the result is still right, using the flag and only the logs since the
    /// last check. If this returns false, a full `check()` is needed.
    func confirmResult() async -> Bool {
        await confirmResult(readSignal: source.readSignal, readLogs: source.readLogs)
    }

    func confirmResult(
        readSignal: @MainActor () throws -> Bool,
        readLogs: @MainActor (_ since: Date) async throws -> CalibrationLog.Summary
    ) async -> Bool {
        guard let lastChecked, !isChecking else { return false }
        let now = Date.now
        // Overlap with the last check, in case something was logged late.
        guard let flagIsOn = try? readSignal(),
              let newLogs = try? await readLogs(lastChecked - 60),
              resultHolds(flagIsOn: flagIsOn, newLogs: newLogs)
        else { return false }
        self.lastChecked = now
        return true
    }

    private func resultHolds(flagIsOn: Bool, newLogs: CalibrationLog.Summary) -> Bool {
        switch result {
        case .notCalibrating(.agrees):
            !flagIsOn && newLogs.isOverridden != true
        case .notCalibrating(.inconclusive):
            // Only until the logs have an answer.
            !flagIsOn && newLogs.isOverridden == nil && newLogs.isGauging != false
        case .calibrating:
            flagIsOn && newLogs.isOverridden != false && newLogs.isGauging != false
        case .otherFullCharge:
            flagIsOn && newLogs.isOverridden != false && newLogs.isGauging != true
        case .notCalibrating(.unreadable), .notChecked, .checking, .maybeCalibrating, .unsure, .failed:
            false
        }
    }

    private func runCheck(
        retryDelay: Duration,
        readSignal: @MainActor () throws -> Bool,
        readLogs: @MainActor () async throws -> CalibrationLog.Summary
    ) async {
        do {
            let flagIsOn = try readSignal()
            lastChecked = .now
            result = .checking(flagIsOn: flagIsOn)

            var outcome = await compareWithLogs(flagIsOn: flagIsOn, readLogs)
            switch outcome {
            case .unsure(.onlyFlagIsOn), .unsure(.onlyLogsAreOn),
                .maybeCalibrating, .otherFullCharge:
                // The flag and logs change moments apart, so look once more.
                try? await Task.sleep(for: retryDelay)
                outcome = await compareWithLogs(flagIsOn: try readSignal(), readLogs)
            default:
                break
            }
            result = outcome
        } catch {
            result = .failed(error.localizedDescription)
            lastChecked = nil
        }
    }

    private func compareWithLogs(
        flagIsOn: Bool,
        _ readLogs: @MainActor () async throws -> CalibrationLog.Summary
    ) async -> Result {
        let logs: CalibrationLog.Summary
        do {
            logs = try await readLogs()
        } catch {
            Self.logger.error("Couldn't read the logs: \(error, privacy: .public)")
            return flagIsOn ? .unsure(.logsUnreadable) : .notCalibrating(.unreadable)
        }

        // The override is only logged when it changes. If it changed before the logs that were
        // searched, the flag says what it is now.
        return switch (flagIsOn, logs.isOverridden ?? flagIsOn, logs.isGauging) {
        case (true, true, true): .calibrating(since: logs.calibratingSince)
        case (true, true, false): .otherFullCharge
        case (true, true, nil): .unsure(.nothingLogged)
        case (true, false, _): .unsure(.onlyFlagIsOn)
        case (false, true, true): .maybeCalibrating
        case (false, true, _): .unsure(.onlyLogsAreOn)
        case (false, false, _):
            logs.isOverridden == false || logs.isGauging == false
                ? .notCalibrating(.agrees) : .notCalibrating(.inconclusive)
        }
    }
}
