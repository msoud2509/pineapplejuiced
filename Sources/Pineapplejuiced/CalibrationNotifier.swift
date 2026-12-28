import OSLog
import UserNotifications

/// Sends a Mac notification when a calibration starts and when it ends.
@MainActor
struct CalibrationNotifier {
    enum Event: String {
        /// Only the logs show a calibration, so the flag may be broken.
        case maybeStarted
        case started
        case ended

        var title: String {
            switch self {
            case .maybeStarted: "Battery may be calibrating"
            case .started: "Battery calibration started"
            case .ended: "Battery calibration ended"
            }
        }

        var body: String {
            switch self {
            case .maybeStarted: "The macOS logs show a calibration, but the charge limit flag is off."
            case .started: "macOS is overriding your charge limit to calibrate the battery."
            case .ended: "macOS is no longer overriding your charge limit to calibrate the battery."
            }
        }
    }

    /// Saved, so reopening the app during a calibration doesn't notify again.
    private static let lastEventKey = "lastNotifiedCalibrationEvent"

    private static let logger = Logger(
        subsystem: "io.github.msoud2509.pineapplejuiced", category: "CalibrationNotifier"
    )

    var defaults = UserDefaults.standard
    /// Nil with `swift run`, since macOS only allows notifications from a packaged app.
    private let center = Bundle.main.bundleIdentifier == nil
        ? nil : UNUserNotificationCenter.current()

    /// What to notify about, or nil if nothing changed or the result isn't certain.
    static func event(for result: CalibrationStatus.Result, lastEvent: Event?) -> Event? {
        let isOngoing = lastEvent == .started || lastEvent == .maybeStarted
        return switch result {
        case .calibrating: lastEvent == .started ? nil : .started
        // The flag can turn off just before the logs do, so this says nothing after a sure start.
        case .maybeCalibrating: isOngoing ? nil : .maybeStarted
        case .notCalibrating, .otherFullCharge: isOngoing ? .ended : nil
        case .notChecked, .checking, .unsure, .failed: nil
        }
    }

    func requestPermission() async {
        do {
            _ = try await center?.requestAuthorization(options: [.alert, .sound])
        } catch {
            Self.logger.error("Couldn't ask to send notifications: \(error, privacy: .public)")
        }
    }

    func update(for result: CalibrationStatus.Result) async {
        let lastEvent = defaults.string(forKey: Self.lastEventKey).flatMap(Event.init)
        guard let center,
              let event = Self.event(for: result, lastEvent: lastEvent)
        else { return }

        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = event.body
        content.sound = .default
        do {
            // Sharing an identifier makes the end replace the start in Notification Center.
            try await center.add(
                UNNotificationRequest(identifier: "calibration", content: content, trigger: nil)
            )
            defaults.set(event.rawValue, forKey: Self.lastEventKey)
        } catch {
            Self.logger.error("Couldn't notify: \(error, privacy: .public)")
        }
    }
}
