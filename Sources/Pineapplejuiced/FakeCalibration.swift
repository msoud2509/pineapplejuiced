#if DEBUG
import Foundation

/// Fakes a calibration that starts and ends within seconds, to see the real notifications.
/// Only debug builds have this. See the README for how to run it.
@MainActor
final class FakeCalibration {
    static var isRequested: Bool { CommandLine.arguments.contains("--fake-calibration") }

    /// Settings kept apart from the real ones, and cleared on each launch.
    static let defaults: UserDefaults = {
        let suiteName = "io.github.msoud2509.pineapplejuiced.fake-calibration"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }()

    private let delay: Duration
    private let send: (CalibrationNotifier.Event) async throws -> Void
    private let flagChanges: AsyncStream<Void>
    private let flagChanged: AsyncStream<Void>.Continuation
    private var isOn = false
    private var changedAt = Date.now

    init(
        delay: Duration = .seconds(5),
        send: @escaping (CalibrationNotifier.Event) async throws -> Void = {
            // Its own group, so it doesn't mix with real notifications.
            try await CalibrationNotifier.sendToMac($0, group: "fake-calibration")
        }
    ) {
        self.delay = delay
        self.send = send
        (flagChanges, flagChanged) = AsyncStream.makeStream()
    }

    /// Starts the fake calibration after the delay, and returns a monitor that sees it.
    func start() -> CalibrationMonitor {
        change(to: true)
        return CalibrationMonitor(status: CalibrationStatus(source: source), notifier: notifier)
    }

    private var source: CalibrationSource {
        CalibrationSource(
            flagChanges: { self.flagChanges },
            readSignal: { self.isOn },
            readLogs: { _ in
                CalibrationLog.Summary(CalibrationLog.Entry.Source.allCases.map {
                    CalibrationLog.Entry(date: self.changedAt, source: $0, isOn: self.isOn)
                })
            }
        )
    }

    private var notifier: CalibrationNotifier {
        CalibrationNotifier(defaults: Self.defaults) { event in
            try await self.send(event)
            // Waiting for this leaves time to answer the permission prompt.
            if event == .started { self.change(to: false) }
        }
    }

    private func change(to isOn: Bool) {
        Task {
            try? await Task.sleep(for: delay)
            self.isOn = isOn
            changedAt = .now
            flagChanged.yield()
        }
    }
}
#endif
