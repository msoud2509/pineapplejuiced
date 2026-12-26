import notify

enum CalibrationSignal {
    static let systemName = "com.apple.system.powersources.chargingtofulloverride"

    enum Failure: Error, Equatable {
        case notify(status: UInt32)
        case unexpectedState(UInt64)
    }

    static func isCalibrating(name: String = systemName) throws -> Bool {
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
