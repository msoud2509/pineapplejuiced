import Foundation
import Testing
@testable import Pineapplejuiced

@MainActor
@Suite struct MenuBarIconTests {
    @Test func isShownUntilRemovedAndRemembersIt() throws {
        let name = "local.pineapplejuiced.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        let icon = MenuBarIcon(defaults: defaults)
        #expect(icon.isShown)
        icon.isShown = false
        #expect(!MenuBarIcon(defaults: defaults).isShown)
        icon.isShown = true
        #expect(MenuBarIcon(defaults: defaults).isShown)
    }
}
