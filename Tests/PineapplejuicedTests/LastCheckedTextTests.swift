import Foundation
import Testing
@testable import Pineapplejuiced

@Suite struct LastCheckedTextTests {
    @Test(arguments: [
        (0, "just now"),
        (59, "just now"),
        (60, "1 minute ago"),
        (5 * 60, "5 minutes ago"),
        (60 * 60, "1 hour ago"),
        (3 * 60 * 60, "3 hours ago"),
        (2 * 24 * 60 * 60, "2 days ago"),
    ] as [(TimeInterval, String)])
    func describesElapsedTime(secondsAgo: TimeInterval, expected: String) {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        #expect(lastCheckedText(now - secondsAgo, now: now) == expected)
    }
}
