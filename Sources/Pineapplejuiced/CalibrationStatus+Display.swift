import SwiftUI

/// How the popup shows the result.
extension CalibrationStatus {
    var text: String {
        switch result {
        case .notChecked: "Not checked yet"
        case .checking(flagIsOn: true): "Charge limit is overridden"
        case .checking(flagIsOn: false), .notCalibrating: "Not calibrating"
        case .calibrating: "Mac is currently calibrating"
        case .otherFullCharge: "Charge limit overridden, not calibrating"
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
        case .otherFullCharge: "macOS didn't log a calibration request for it."
        case .unsure(.onlyFlagIsOn): "The charge limit is overridden, but logs say it isn't."
        case .unsure(.onlyLogsAreOn): "Logs say the charge limit is overridden, but the flag is off."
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
        case .checking(flagIsOn: true), .unsure: "questionmark.circle.fill"
        }
    }

    var symbolColor: Color {
        switch result {
        case .calibrating: .red
        case .checking(flagIsOn: true), .otherFullCharge, .unsure: .orange
        case .notChecked, .checking(flagIsOn: false), .notCalibrating, .failed: .secondary
        }
    }
}
