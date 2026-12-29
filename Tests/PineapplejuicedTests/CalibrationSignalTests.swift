import Foundation
import notify
import Testing
@testable import Pineapplejuiced

/// A made-up signal, so tests never touch the real one.
private final class FakeSignal {
    let name = "local.pineapplejuiced.test.\(UUID().uuidString)"
    private var token: Int32 = 0

    init(state: UInt64) throws {
        try #require(notify_register_check(name, &token) == NOTIFY_STATUS_OK)
        try #require(notify_set_state(token, state) == NOTIFY_STATUS_OK)
    }

    func change(to state: UInt64) throws {
        try #require(notify_set_state(token, state) == NOTIFY_STATUS_OK)
        try #require(notify_post(name) == NOTIFY_STATUS_OK)
    }

    deinit { notify_cancel(token) }
}

@Suite struct CalibrationSignalTests {
    /// A misspelled or removed signal reads as 0 without an error, so check that
    /// macOS's power service still mentions it.
    @Test func macOSKnowsTheSignal() throws {
        let powerd = URL(filePath: "/System/Library/CoreServices/powerd.bundle/powerd")
        let binary = try Data(contentsOf: powerd, options: .mappedIfSafe)
        #expect(binary.range(of: Data(CalibrationSignal.systemName.utf8)) != nil)
    }

    @Test(arguments: [(0, false), (1, true)] as [(UInt64, Bool)])
    func readsState(state: UInt64, expected: Bool) throws {
        let signal = try FakeSignal(state: state)
        #expect(try CalibrationSignal.isChargeLimitOverridden(name: signal.name) == expected)
    }

    @Test func unexpectedStateThrows() throws {
        let signal = try FakeSignal(state: 7)
        #expect(throws: CalibrationSignal.Failure.unexpectedState(7)) {
            try CalibrationSignal.isChargeLimitOverridden(name: signal.name)
        }
    }

    @Test(.timeLimit(.minutes(1))) func reportsChanges() async throws {
        let signal = try FakeSignal(state: 0)
        var changes = CalibrationSignal.changes(name: signal.name).makeAsyncIterator()
        for state in [1, 0] as [UInt64] {
            try signal.change(to: state)
            try #require(await changes.next() != nil)
            #expect(try CalibrationSignal.isChargeLimitOverridden(name: signal.name) == (state == 1))
        }
    }

    /// Why a missing signal looks the same as "not overridden".
    @Test func signalThatWasNeverSetReadsAsNotOverridden() throws {
        let name = "local.pineapplejuiced.test.\(UUID().uuidString)"
        #expect(try !CalibrationSignal.isChargeLimitOverridden(name: name))
    }
}
