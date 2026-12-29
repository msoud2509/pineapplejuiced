import Foundation
import Observation

/// Whether the icon is in the menu bar, saved between launches.
///
/// This isn't `@AppStorage` because SwiftUI then ignores the change that brings the icon back
/// if the app was launched with it hidden.
@MainActor
@Observable
final class MenuBarIcon {
    private static let key = "showsMenuBarIcon"

    @ObservationIgnored private let defaults: UserDefaults

    var isShown: Bool {
        didSet { defaults.set(isShown, forKey: Self.key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isShown = defaults.object(forKey: Self.key) as? Bool ?? true
    }
}
