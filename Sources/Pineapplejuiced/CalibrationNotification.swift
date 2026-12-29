import Foundation

/// Something to notify the user about, and how to word it.
enum CalibrationNotification: Equatable {
    /// `since` is nil if the start wasn't logged.
    case started(since: Date?)
    case ended
    /// It started and ended without a notification, such as while the Mac was asleep.
    case missed(start: Date)

    var title: String {
        switch self {
        case .started: "Battery is calibrating"
        case .ended: "Battery calibration ended"
        case .missed: "Battery calibrated while you were away"
        }
    }

    var body: String {
        switch self {
        case .started(since: nil):
            "macOS is overriding your charge limit to calibrate the battery."
        case .started(let since?):
            "macOS has been overriding your charge limit to calibrate the battery since "
                + "\(since.formatted(.dateTime.month().day().hour().minute()))."
        case .ended:
            "macOS is no longer overriding your charge limit to calibrate the battery."
        case .missed(let start):
            "It started \(start.formatted(.dateTime.month().day().hour().minute())) and is over now."
        }
    }
}
