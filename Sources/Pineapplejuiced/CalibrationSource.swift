import Foundation

/// Where the flag and logs are read from, which is macOS unless a calibration is being faked.
@MainActor
struct CalibrationSource {
    var flagChanges: () -> AsyncStream<Void> = { CalibrationSignal.changes() }
    var readSignal: @MainActor () throws -> Bool = {
        try CalibrationSignal.isChargeLimitOverridden()
    }
    var readLogs: @MainActor (_ since: Date) async throws -> CalibrationLog.Summary = {
        try await CalibrationLog.summary(since: $0)
    }
}
