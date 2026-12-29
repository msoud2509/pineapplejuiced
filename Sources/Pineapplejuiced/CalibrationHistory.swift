import Foundation
import OSLog

/// A calibration the app has seen, which stays saved after macOS deletes its logs.
struct Calibration: Codable, Equatable, Identifiable, Sendable {
    enum End: Codable, Equatable, Sendable {
        case logged(Date)
        /// The end wasn't logged, but by this time it was over.
        case notLogged(by: Date)

        var date: Date {
            switch self {
            case .logged(let date), .notLogged(by: let date): date
            }
        }
    }

    var id = UUID()
    /// Nil if the start wasn't logged.
    var start: Date?
    /// When the app first saw it, to have a date even if the start wasn't logged.
    var seen: Date
    /// Nil while it's still running.
    var end: End?
    /// The last notification that was handled for it.
    var notified: CalibrationNotification.Kind?

    var knownSince: Date { start ?? seen }

    func overlaps(_ other: Calibration) -> Bool {
        knownSince <= other.end?.date ?? .distantFuture
            && other.knownSince <= end?.date ?? .distantFuture
    }
}

/// Saves calibrations, since macOS can delete their logs within days.
@MainActor
final class CalibrationHistory {
    private struct Saved: Codable {
        var calibrations: [Calibration] = []
        var lastRead: Date?
    }

    private static let key = "calibrationHistory"
    private static let logger = Logger(
        subsystem: "io.github.msoud2509.pineapplejuiced", category: "CalibrationHistory"
    )
    /// How long after battery gauging stops asking that the override turning off is still the
    /// same event. Later, it can be macOS logging that it's off again, such as after a restart.
    private static let endLogDelay: TimeInterval = 60

    private let defaults: UserDefaults
    private var saved: Saved

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        do {
            saved = try defaults.data(forKey: Self.key)
                .map { try JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        } catch {
            Self.logger.error("Couldn't load saved calibrations: \(error, privacy: .public)")
            saved = Saved()
        }
    }

    var calibrations: [Calibration] { saved.calibrations }
    /// When the logs were last read successfully.
    var lastRead: Date? { saved.lastRead }

    /// Saves the calibrations in these logs. Reading the same logs again changes nothing.
    func add(_ entries: [CalibrationLog.Entry], readAt: Date) {
        if let index = ongoingIndex {
            var found = Self.calibrations(in: entries, continuing: saved.calibrations[index])
            saved.calibrations[index] = found.removeFirst()
            merge(found)
        } else {
            merge(Self.calibrations(in: entries))
        }
        if lastRead == nil {
            // These ended before the app was first opened, so they aren't news.
            for index in saved.calibrations.indices where saved.calibrations[index].end != nil {
                saved.calibrations[index].notified = .ended
            }
        }
        saved.lastRead = readAt
        save()
    }

    /// Updates the ongoing calibration with what the flag and logs say together.
    func settle(_ result: CalibrationStatus.Result, at now: Date = .now) {
        switch result {
        case .calibrating(let since):
            if let index = ongoingIndex {
                guard saved.calibrations[index].start == nil, since != nil else { return }
                saved.calibrations[index].start = since
            } else {
                saved.calibrations.append(Calibration(start: since, seen: now))
            }
        case .maybeCalibrating:
            guard ongoingIndex == nil else { return }
            saved.calibrations.append(Calibration(seen: now))
        case .notCalibrating(.agrees), .otherFullCharge:
            guard let index = ongoingIndex else { return }
            saved.calibrations[index].end = .notLogged(by: now)
        case .notCalibrating(.inconclusive), .notCalibrating(.unreadable),
            .notChecked, .checking, .unsure, .failed:
            return
        }
        save()
    }

    func markNotified(_ kind: CalibrationNotification.Kind, id: Calibration.ID) {
        guard let index = saved.calibrations.firstIndex(where: { $0.id == id }) else { return }
        saved.calibrations[index].notified = kind
        save()
    }

    private var ongoingIndex: Int? { saved.calibrations.lastIndex { $0.end == nil } }

    private func merge(_ found: [Calibration]) {
        for calibration in found {
            guard let index = saved.calibrations.firstIndex(where: calibration.overlaps) else {
                saved.calibrations.append(calibration)
                continue
            }
            // Already saved, but these logs may know more about it.
            if saved.calibrations[index].start == nil {
                saved.calibrations[index].start = calibration.start
            }
            if case .notLogged = saved.calibrations[index].end, case .logged = calibration.end {
                saved.calibrations[index].end = calibration.end
            }
        }
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(saved), forKey: Self.key)
        } catch {
            Self.logger.error("Couldn't save calibrations: \(error, privacy: .public)")
        }
    }

    /// Finds each calibration in the logs. If one is already ongoing, it's the first result.
    private static func calibrations(
        in entries: [CalibrationLog.Entry], continuing ongoing: Calibration? = nil
    ) -> [Calibration] {
        var found = ongoing.map { [$0] } ?? []
        var isGauging = ongoing != nil
        var isOverridden = ongoing != nil
        /// When battery gauging ended the last calibration, until the override is logged.
        var gaugingEnded: Date?

        for entry in entries where ongoing.map({ entry.date > $0.knownSince }) ?? true {
            let last = found.indices.last
            let isOngoing = last.map { found[$0].end == nil } ?? false
            // The clock can be wrong right after a restart, so an end may look too early.
            let end = last.map { max(entry.date, found[$0].knownSince) } ?? entry.date

            switch (entry.source, entry.isOn) {
            case (.gauging, true):
                isGauging = true
            case (.gauging, false):
                isGauging = false
                if let last, isOngoing {
                    found[last].end = .notLogged(by: end)
                    gaugingEnded = entry.date
                    // The next calibration logs its own override.
                    isOverridden = false
                }
            case (.override, true):
                isOverridden = true
                gaugingEnded = nil
            case (.override, false):
                isOverridden = false
                let justEnded = gaugingEnded.map {
                    abs(entry.date.timeIntervalSince($0)) <= endLogDelay
                } ?? false
                if let last, isOngoing || justEnded { found[last].end = .logged(end) }
                gaugingEnded = nil
            }
            if isGauging, isOverridden, found.last.map({ $0.end != nil }) ?? true {
                found.append(Calibration(start: entry.date, seen: entry.date))
            }
        }
        return found
    }
}
