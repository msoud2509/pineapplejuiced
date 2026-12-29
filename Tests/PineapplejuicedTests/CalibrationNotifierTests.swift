import Foundation
import Testing
@testable import Pineapplejuiced

/// Sends to a list instead of the Mac, and forgets what was sent after each test.
@MainActor
@Suite final class CalibrationNotifierTests {
    private struct NotAllowed: Error {}

    private let suiteName = "local.pineapplejuiced.test.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private var sent: [CalibrationNotification.Kind] = []
    private var isAllowed = true

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    /// A new notifier each time, as if the app was reopened.
    private func update(_ results: CalibrationStatus.Result...) async {
        for result in results {
            await CalibrationNotifier(defaults: defaults) { [self] notification in
                guard isAllowed else { throw NotAllowed() }
                sent.append(notification.kind)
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

    @Test(arguments: [
        (.calibrating(since: nil), .started),
        (.maybeCalibrating, .maybeStarted),
    ] as [(CalibrationStatus.Result, CalibrationNotification.Kind)])
    func startIsRetriedUntilSent(result: CalibrationStatus.Result, kind: CalibrationNotification.Kind) async {
        isAllowed = false
        await update(result, result, result)
        #expect(sent.isEmpty)
        isAllowed = true
        await update(result, result)
        #expect(sent == [kind])
    }

    @Test func startIsNotSentAfterItEnded() async {
        isAllowed = false
        await update(.calibrating(since: nil), .notCalibrating(.agrees))
        isAllowed = true
        await update(.notCalibrating(.agrees))
        #expect(sent.isEmpty)
    }

    /// An old "ended" shouldn't show up days later.
    @Test func blockedEndIsNotRetried() async {
        await update(.calibrating(since: nil))
        isAllowed = false
        await update(.notCalibrating(.agrees))
        isAllowed = true
        await update(.notCalibrating(.agrees))
        #expect(sent == [.started])
    }

    @Test func blockedEndDoesNotHideTheNextStart() async {
        await update(.calibrating(since: nil))
        isAllowed = false
        await update(.notCalibrating(.agrees))
        isAllowed = true
        await update(.calibrating(since: nil), .notCalibrating(.agrees))
        #expect(sent == [.started, .started, .ended])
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
