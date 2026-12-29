import OSLog
import UserNotifications

/// Sends a Mac notification when a calibration starts, when it ends, or if it was missed.
@MainActor
final class CalibrationNotifier {
    private enum Failure: Error {
        case notPackaged
        case notAllowed
    }

    private static let logger = Logger(category: "CalibrationNotifier")

    /// Nil with `swift run`, since macOS only allows notifications from a packaged app.
    static let center = Bundle.main.bundleIdentifier == nil
        ? nil : UNUserNotificationCenter.current()

    private static let reportedUntilKey = "calibrationsReportedUntil"

    private let defaults: UserDefaults
    private let send: (CalibrationNotification) async throws -> Void
    /// Whether the user was told about a calibration, but not yet about its end.
    private var hasNotifiedStart = false

    /// Calibrations that started before this were already reported. Saved, so that reopening the
    /// app doesn't report them again.
    private var reportedUntil: Date {
        get { defaults.object(forKey: Self.reportedUntilKey) as? Date ?? .distantPast }
        set { defaults.set(newValue, forKey: Self.reportedUntilKey) }
    }

    init(
        defaults: UserDefaults = .standard,
        send: @escaping (CalibrationNotification) async throws -> Void = sendToMac
    ) {
        self.defaults = defaults
        self.send = send
    }

    func requestPermission() async {
        guard let center = Self.center else { return }
        await NotificationPermission.request(from: center)
    }

    /// Notifies if a calibration started, ended, or was missed. Unclear results change nothing.
    /// `lastStart` is when the latest logged calibration started, even if it's over.
    func update(for result: CalibrationStatus.Result, lastStart: Date?) async {
        switch result {
        case .calibrating(let since) where !hasNotifiedStart:
            // Set before sending, so a check that finishes meanwhile doesn't notify twice.
            hasNotifiedStart = true
            // If it couldn't be sent, the next check tries again.
            hasNotifiedStart = await trySending(.started(since: since))
        case .notCalibrating where hasNotifiedStart, .otherFullCharge where hasNotifiedStart:
            hasNotifiedStart = false
            if await trySending(.ended) { reportedUntil = .now }
        case .notCalibrating, .otherFullCharge:
            guard let lastStart, lastStart > reportedUntil else { return }
            if await trySending(.missed(start: lastStart)) { reportedUntil = .now }
        case .calibrating, .notChecked, .checking, .unsure, .failed:
            break
        }
    }

    private func trySending(_ notification: CalibrationNotification) async -> Bool {
        do {
            try await send(notification)
            return true
        } catch {
            Self.logger.error("Couldn't notify: \(error, privacy: .public)")
            return false
        }
    }

    static func sendToMac(_ notification: CalibrationNotification) async throws {
        guard let center else { throw Failure.notPackaged }
        // macOS drops notifications that aren't allowed without an error, so they'd count as sent.
        switch await center.notificationSettings().authorizationStatus {
        case .denied, .notDetermined: throw Failure.notAllowed
        default: break
        }
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        // Otherwise an old "calibrating" would stay in Notification Center after the "ended".
        let old = await center.deliveredNotifications().map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: old)
        try await center.add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }
}
