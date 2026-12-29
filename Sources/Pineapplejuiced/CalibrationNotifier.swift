import OSLog
import UserNotifications

/// Sends a Mac notification when a calibration starts and when it ends.
@MainActor
struct CalibrationNotifier {
    /// Saved, so reopening the app during a calibration doesn't notify again.
    private static let lastEventKey = "lastNotifiedCalibrationEvent"

    private static let logger = Logger(
        subsystem: "io.github.msoud2509.pineapplejuiced", category: "CalibrationNotifier"
    )

    var defaults = UserDefaults.standard
    var send: (CalibrationEvent) async throws -> Void = { try await Self.sendToMac($0) }

    /// Nil with `swift run`, since macOS only allows notifications from a packaged app.
    static let center = Bundle.main.bundleIdentifier == nil
        ? nil : UNUserNotificationCenter.current()

    /// What to notify about, or nil if nothing changed or the result isn't certain.
    static func event(
        for result: CalibrationStatus.Result, last: CalibrationEvent.Kind?
    ) -> CalibrationEvent? {
        let isOngoing = last == .started || last == .maybeStarted
        return switch result {
        case .calibrating(let since): last == .started ? nil : .started(since: since)
        // The flag can turn off just before the logs do, so this says nothing after a sure start.
        case .maybeCalibrating: isOngoing ? nil : .maybeStarted
        case .notCalibrating(.agrees), .otherFullCharge: isOngoing ? .ended : nil
        // The logs didn't confirm the end, and the flag alone may be broken.
        case .notCalibrating(.inconclusive), .notCalibrating(.unreadable): nil
        case .notChecked, .checking, .unsure, .failed: nil
        }
    }

    func requestPermission() async {
        guard let center = Self.center else { return }
        await NotificationPermission.request(from: center)
    }

    func update(for result: CalibrationStatus.Result) async {
        let last = defaults.string(forKey: Self.lastEventKey).flatMap(CalibrationEvent.Kind.init)
        guard let event = Self.event(for: result, last: last) else { return }
        do {
            try await send(event)
        } catch {
            Self.logger.error("Couldn't notify: \(error, privacy: .public)")
            // A start is worth retrying while it's still calibrating. An end would only get old,
            // and hide the next start until it was sent.
            guard event == .ended else { return }
        }
        defaults.set(event.kind.rawValue, forKey: Self.lastEventKey)
    }

    private enum Failure: Error {
        case notPackaged
        case notAllowed
    }

    static func sendToMac(_ event: CalibrationEvent) async throws {
        guard let center else { throw Failure.notPackaged }
        // macOS drops notifications that aren't allowed without an error, so they'd count as sent.
        switch await center.notificationSettings().authorizationStatus {
        case .denied, .notDetermined: throw Failure.notAllowed
        default: break
        }
        let message = event.message(sentAt: .now)
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = .default
        content.threadIdentifier = "calibration"
        // A reused identifier can update an old notification without showing the new one.
        try await center.add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }
}
