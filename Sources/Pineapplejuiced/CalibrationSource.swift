import Foundation

/// Where the flag and logs are read from, which is macOS unless it's faked.
@MainActor
struct CalibrationSource {
    var readSignal: @MainActor () throws -> Bool = {
        try CalibrationSignal.isChargeLimitOverridden()
    }
    var readLogs: @MainActor () async throws -> CalibrationLog.Summary = {
        try await CalibrationLog.summary(since: .now - CalibrationLog.lookback)
    }
}
