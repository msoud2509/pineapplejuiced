import OSLog
import UserNotifications

/// Sends a Mac notification when a calibration starts and when it ends.
@MainActor
struct CalibrationNotifier {
    private static let logger = Logger(
        subsystem: "io.github.msoud2509.pineapplejuiced", category: "CalibrationNotifier"
    )

    let history: CalibrationHistory
    var send: (CalibrationNotification) async throws -> Void = { try await Self.sendToMac($0) }

    /// Nil with `swift run`, since macOS only allows notifications from a packaged app.
    static let center = Bundle.main.bundleIdentifier == nil
        ? nil : UNUserNotificationCenter.current()

    /// What to notify about, or nil if nothing changed or the result isn't certain.
    /// `isLatest` is false if a newer calibration has started, so this one is surely over.
    static func notification(
        for calibration: Calibration, isLatest: Bool = true, result: CalibrationStatus.Result
    ) -> CalibrationNotification? {
        switch (calibration.end, calibration.notified, result) {
        // The logs may still be coming in.
        case (_, _, .checking), (_, .ended, _): nil
        case (nil, .started, _): nil
        case (nil, _, .calibrating): .started(since: calibration.start)
        // The flag can turn off just before the logs do, so this says nothing after a sure start.
        case (nil, nil, .maybeCalibrating): .maybeStarted
        case (nil, _, _): nil
        // The logs say it ended, but the flag doesn't agree or couldn't be read. With only the logs
        // on, the flag does agree, and just the log of the override turning off is missing.
        case (_?, _, .unsure(let doubt)) where isLatest && doubt != .onlyLogsAreOn: nil
        case (_?, _, .failed) where isLatest: nil
        case (_?, .started, _), (_?, .maybeStarted, _): .ended
        case (let end?, nil, _):
            calibration.start.map { start in
                if case .logged(let date) = end { .missed(start: start, end: date) }
                else { .missed(start: start, end: nil) }
            }
        }
    }

    func requestPermission() async {
        guard let center = Self.center else { return }
        await NotificationPermission.request(from: center)
    }

    func update(for result: CalibrationStatus.Result) async {
        let calibrations = history.calibrations
        for calibration in calibrations {
            guard let notification = Self.notification(
                for: calibration, isLatest: calibration.id == calibrations.last?.id, result: result
            ) else { continue }
            // An end would only get old, so it isn't retried. Marking it first means that if the
            // calibration resumes while this is being sent, that isn't overwritten.
            let isEnd = notification.kind == .ended
            if isEnd { history.markNotified(.ended, id: calibration.id) }
            do {
                try await send(notification)
                // A start is worth retrying while it's still calibrating.
                if !isEnd { history.markNotified(notification.kind, id: calibration.id) }
            } catch {
                Self.logger.error("Couldn't notify: \(error, privacy: .public)")
            }
        }
    }

    private enum Failure: Error {
        case notPackaged
        case notAllowed
    }

    static func sendToMac(_ notification: CalibrationNotification) async throws {
        guard let center else { throw Failure.notPackaged }
        // macOS drops notifications that aren't allowed without an error, so they'd count as sent.
        switch await center.notificationSettings().authorizationStatus {
        case .denied, .notDetermined: throw Failure.notAllowed
        default: break
        }
        let message = notification.message(sentAt: .now)
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        content.sound = .default
        content.threadIdentifier = "calibration"
        // Otherwise an old "started" would stay in Notification Center after the "ended".
        // Ends stay, since more than one calibration may have been missed.
        let oldStarts = await center.deliveredNotifications().map(\.request.identifier)
            .filter { !$0.hasPrefix(CalibrationNotification.Kind.ended.rawValue) }
        center.removeDeliveredNotifications(withIdentifiers: oldStarts)
        // A reused identifier can update an old notification without showing the new one.
        let identifier = "\(notification.kind.rawValue)-\(UUID().uuidString)"
        try await center.add(
            UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        )
    }
}
