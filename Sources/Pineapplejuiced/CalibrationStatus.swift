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

    private static let logger = Logger(category: "CalibrationStatus")

    private let source: CalibrationSource
    private(set) var result = Result.notChecked
    private(set) var lastChecked: Date?
    /// When the latest calibration in the logs started, even if it's over.
    private(set) var lastStart: Date?

    init(source: CalibrationSource = CalibrationSource()) {
        self.source = source
    }

    var isChecking: Bool {
        if case .checking = result { true } else { false }
    }

    /// Reads the flag right away, then verifies it with the logs, which takes a few seconds.
    func check() async {
        guard !isChecking else { return }
        do {
            let flagIsOn = try source.readSignal()
            lastChecked = .now
            result = .checking(flagIsOn: flagIsOn)
            result = await compareWithLogs(flagIsOn: flagIsOn)
        } catch {
            result = .failed(error.localizedDescription)
            lastChecked = nil
        }
    }

    private func compareWithLogs(flagIsOn: Bool) async -> Result {
        let logs: CalibrationLog.Summary
        do {
            logs = try await source.readLogs()
            lastStart = logs.lastStart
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
        case (false, true, _): .unsure(.onlyLogsAreOn)
        case (false, false, _):
            logs.isOverridden == false || logs.isGauging == false
                ? .notCalibrating(.agrees) : .notCalibrating(.inconclusive)
        }
    }
}
