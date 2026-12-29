import Foundation

/// Settings for one test, which are forgotten after it.
final class TestDefaults {
    private let suiteName = "local.pineapplejuiced.test.\(UUID().uuidString)"
    let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suiteName)! }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
}
