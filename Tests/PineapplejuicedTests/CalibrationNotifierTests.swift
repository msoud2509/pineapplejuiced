import Foundation
import Testing
@testable import Pineapplejuiced

/// Sends to a list instead of the Mac, and forgets what was sent after each test.
@MainActor
@Suite final class CalibrationNotifierTests {
    typealias Event = CalibrationNotifier.Event

    private struct NotAllowed: Error {}

    private let suiteName = "local.pineapplejuiced.test.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private var sent: [Event] = []
    private var isAllowed = true

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    /// A new notifier each time, as if the app was reopened.
    private func update(_ results: CalibrationStatus.Result...) async {
        for result in results {
            await CalibrationNotifier(defaults: defaults) { [self] event in
                guard isAllowed else { throw NotAllowed() }
                sent.append(event)
            }.update(for: result)
        }
    }

    @Test func notifiesOfStartAndEndOnce() async {
        await update(
            .notCalibrating(.agrees), .calibrating(since: nil), .calibrating(since: nil),
            .notCalibrating(.agrees), .notCalibrating(.agrees)
        )
        #expect(sent == [.started, .ended])
    }

    @Test func failedNotificationIsSentByALaterUpdate() async {
        isAllowed = false
        await update(.calibrating(since: nil))
        #expect(sent.isEmpty)
        isAllowed = true
        await update(.calibrating(since: nil), .calibrating(since: nil))
        #expect(sent == [.started])
    }

    /// With a broken flag, one failed log read shouldn't end and restart a calibration.
    @Test(arguments: [.unreadable, .inconclusive] as [CalibrationStatus.LogSupport])
    func onlyConfirmedEndIsSent(support: CalibrationStatus.LogSupport) async {
        await update(.maybeCalibrating, .notCalibrating(support), .maybeCalibrating)
        #expect(sent == [.maybeStarted])
        await update(.notCalibrating(support), .notCalibrating(.agrees))
        #expect(sent == [.maybeStarted, .ended])
    }
}
