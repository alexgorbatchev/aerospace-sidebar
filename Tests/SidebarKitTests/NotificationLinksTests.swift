import Foundation
@testable import SidebarKit
import SwiftUI
import Testing

struct NotificationLinksTests {
    /// Written-out web links count, wherever they sit in the text, without the punctuation after them.
    @Test func findsWebLinksWrittenOut() {
        let text = "Build failed: https://ci.example.com/runs/42?tab=log. Docs at HTTP://example.org/guide, see you."

        let urls = NotificationLinks.links(in: text).map(\.url.absoluteString)

        #expect(urls == ["https://ci.example.com/runs/42?tab=log", "HTTP://example.org/guide"])
    }

    /// A card's body runs again on every hover change, so a later search uses what the first one found.
    @Test func searchesEachTextOnce() {
        let text = "Deploy \(UUID()) at https://ci.example.com/runs/42"
        #expect(NotificationLinks.links(in: text).map(\.url.absoluteString) == ["https://ci.example.com/runs/42"])

        #expect(NotificationLinks.found.value(for: text) { _ in [] }.map(\.url.absoluteString) == ["https://ci.example.com/runs/42"])
    }

    /// A text's value is made once until the cache, which never holds more than its limit, starts over.
    @Test func cachesAValuePerText() {
        let cache = TextCache<Int>(limit: 2)
        var made = 0
        func value(_ text: String) -> Int {
            cache.value(for: text) { made += 1; return $0.count }
        }

        let values: [Int] = [value("a"), value("a"), value("bb")]
        #expect(values == [1, 1, 2])
        #expect(made == 2)
        #expect(value("ccc") == 3)
        #expect(cache.count == 1)
        #expect(value("a") == 1)
        #expect(made == 4)
    }

    /// Other schemes could launch apps, and bare names are not meant as links.
    @Test(arguments: [
        "Run deploy.sh on zoom.us",
        "Mail me at someone@example.com",
        "mailto:someone@example.com",
        "Open aerospace-sidebar://notification/push?title=x",
        "See file:///etc/hosts",
        "No links here",
    ])
    func ignoresAnythingElse(text: String) {
        #expect(NotificationLinks.links(in: text).isEmpty)
    }

    /// Only the link itself is marked and underlined; the text around it is untouched.
    @Test func marksOnlyTheLinks() throws {
        let text = "Open https://example.com/a now"
        let underline = Color.primary.opacity(0.35)

        let linked = NotificationLinks.linked(text, underline: underline)

        #expect(String(linked.characters) == text)
        let runs = linked.runs.map { (String(linked[$0.range].characters), $0.link, $0.underlineStyle) }
        #expect(runs.count == 3)
        #expect(runs[0].0 == "Open " && runs[0].1 == nil && runs[0].2 == nil)
        #expect(runs[1].0 == "https://example.com/a" && runs[1].1 == URL(string: "https://example.com/a"))
        #expect(runs[1].2 == Text.LineStyle(pattern: .solid, color: underline))
        #expect(runs[2].0 == " now" && runs[2].1 == nil && runs[2].2 == nil)
    }
}
