import Foundation
import OSLog

/// Reads charge limit overrides from the logs of macOS's power service.
///
/// The override alone doesn't say why the Mac is charging to full. It only counts as a
/// calibration while battery gauging is also asking for a full charge.
enum CalibrationLog {
    /// If the override changed before this, the flag is used for its current value instead.
    static let lookback: TimeInterval = 24 * 60 * 60 // 24 hours

    enum Failure: Error, Equatable {
        case unexpectedMessage(String)
    }

    struct Entry: Equatable, Sendable {
        enum Source: CaseIterable, Sendable {
            /// Whether battery gauging wants a full charge. Repeated on most battery checks.
            case gauging
            /// Whether the charge limit is overridden, for any reason. Logged when it changes.
            case override

            var category: String {
                switch self {
                case .gauging: "batterygauging"
                case .override: "charging"
                }
            }

            /// How the message starts, which depends on the macOS version. A 0 or 1 follows.
            var messagePrefixes: [String] {
                switch self {
                case .gauging:
                    [
                        "Charge To Full System Level Request:", // macOS 27
                        "Charge To Full Request:", // macOS 26
                    ]
                case .override: ["chargeControl charge to full requested:"]
                }
            }
        }

        let date: Date
        let source: Source
        let isOn: Bool
    }

    /// Where the log entries leave off.
    struct Summary: Equatable, Sendable {
        /// The latest logged values, or nil if there were none.
        private(set) var isGauging: Bool?
        private(set) var isOverridden: Bool?
        /// When the current calibration started, or nil if there is none or its start wasn't logged.
        private(set) var calibratingSince: Date?
        /// When the latest calibration started, even if it's over, or nil if none was logged.
        private(set) var lastStart: Date?

        init(_ entries: [Entry]) {
            for entry in entries {
                switch entry.source {
                case .gauging: isGauging = entry.isOn
                case .override: isOverridden = entry.isOn
                }
                let isCalibrating = isGauging == true && isOverridden == true
                calibratingSince = isCalibrating ? calibratingSince ?? entry.date : nil
                lastStart = calibratingSince ?? lastStart
            }
        }
    }

    /// Searching takes a few seconds, so this runs off the main actor.
    @concurrent
    static func summary(since start: Date) async throws -> Summary {
        let store = try OSLogStore.local()
        let messages = Entry.Source.allCases.flatMap { source in
            source.messagePrefixes.map { prefix in
                NSPredicate(
                    format: "category == %@ AND composedMessage BEGINSWITH %@",
                    source.category, prefix
                )
            }
        }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            NSPredicate(format: #"process == "powerd" AND subsystem == "com.apple.powerd""#),
            NSCompoundPredicate(orPredicateWithSubpredicates: messages),
        ])
        let entries = try store
            .getEntries(at: store.position(date: start), matching: predicate)
            .filter { $0.date >= start }
            .map { try entry(message: $0.composedMessage, date: $0.date) }
        return Summary(entries)
    }

    static func entry(message: String, date: Date) throws -> Entry {
        for source in Entry.Source.allCases {
            for prefix in source.messagePrefixes {
                switch message {
                case prefix + "1": return Entry(date: date, source: source, isOn: true)
                case prefix + "0": return Entry(date: date, source: source, isOn: false)
                default: continue
                }
            }
        }
        throw Failure.unexpectedMessage(message)
    }
}
