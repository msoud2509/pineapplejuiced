import Foundation

/// Something to notify the user about, and how to word it.
enum CalibrationNotification: Equatable {
    /// Only the logs show a calibration, so the flag may be broken.
    case maybeStarted
    /// `since` is nil if the start wasn't logged.
    case started(since: Date?)
    case ended
    /// It started and ended without a notification. `end` is nil if it wasn't logged.
    case missed(start: Date, end: Date?)

    /// Which notification it was, without its details, to remember what was last notified.
    enum Kind: String, Codable {
        case maybeStarted
        case started
        case ended
    }

    struct Message: Equatable {
        let title: String
        let body: String
    }

    /// How long after its start a calibration is described as having started earlier.
    static let lateAfter: TimeInterval = 15 * 60

    var kind: Kind {
        switch self {
        case .maybeStarted: .maybeStarted
        case .started: .started
        case .ended, .missed: .ended
        }
    }

    /// The wording depends on when it's sent, since a notification can be held up.
    func message(sentAt now: Date) -> Message {
        switch self {
        case .maybeStarted:
            Message(
                title: "Battery may be calibrating",
                body: "The macOS logs show a calibration, but the charge limit flag is off."
            )
        case .started(let since?) where now.timeIntervalSince(since) >= Self.lateAfter:
            Message(
                title: "Battery calibration started earlier",
                body: "macOS has been overriding your charge limit to calibrate the battery since "
                    + "\(since.formatted(.dateTime.month().day().hour().minute()))."
            )
        // It may have just started or be hours in, so this doesn't say which.
        case .started(since: nil):
            Message(
                title: "Battery is calibrating",
                body: "macOS is overriding your charge limit to calibrate the battery."
            )
        case .started:
            Message(
                title: "Battery calibration started",
                body: "macOS is overriding your charge limit to calibrate the battery."
            )
        case .ended:
            Message(
                title: "Battery calibration ended",
                body: "macOS is no longer overriding your charge limit to calibrate the battery."
            )
        case .missed(let start, let end?):
            Message(
                title: "Battery calibrated while you were away",
                body: (start..<end).formatted(.interval.month().day().hour().minute())
            )
        case .missed(let start, end: nil):
            Message(
                title: "Battery calibrated while you were away",
                body: "Started \(start.formatted(.dateTime.month().day().hour().minute())). "
                    + "macOS didn't log when it ended."
            )
        }
    }
}
