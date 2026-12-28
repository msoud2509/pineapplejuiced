import Foundation
import notify
import OSLog

/// Stateless utility to read the flag macOS sets while the charge limit is overridden.
/// The flag doesn't say why, so it doesn't prove a calibration (see CalibrationLog.swift).
enum CalibrationSignal {
    static let systemName = "com.apple.system.powersources.chargingtofulloverride"

    enum Failure: LocalizedError, Equatable {
        case notify(status: UInt32)
        case unexpectedState(UInt64)

        var errorDescription: String? {
            switch self {
            case .notify(let status): "macOS couldn't read the flag (error \(status))."
            case .unexpectedState(let state): "macOS returned an unexpected value (\(state))."
            }
        }
    }

    /// Yields whenever macOS says the flag changed, until the stream is cancelled.
    /// Changes that arrive before the last one was handled are combined.
    static func changes(name: String = systemName) -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Void.self, bufferingPolicy: .bufferingNewest(1)
        )
        var token: Int32 = 0
        let status = notify_register_dispatch(name, &token, .global(qos: .utility)) { _ in
            continuation.yield()
        }
        guard status == NOTIFY_STATUS_OK else {
            Logger(subsystem: "io.github.msoud2509.pineapplejuiced", category: "CalibrationSignal")
                .error("Couldn't listen for flag changes: \(status)")
            continuation.finish()
            return stream
        }
        continuation.onTermination = { [token] _ in notify_cancel(token) }
        return stream
    }

    static func isChargeLimitOverridden(name: String = systemName) throws -> Bool {
        var token: Int32 = 0
        var status = notify_register_check(name, &token)
        guard status == NOTIFY_STATUS_OK else {
            throw Failure.notify(status: status)
        }
        defer { notify_cancel(token) }

        var state: UInt64 = 0
        status = notify_get_state(token, &state)
        guard status == NOTIFY_STATUS_OK else {
            throw Failure.notify(status: status)
        }

        switch state {
        case 0: return false
        case 1: return true
        default: throw Failure.unexpectedState(state)
        }
    }
}
