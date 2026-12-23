import os

/// What was worked out from a card's texts, by text. A card evaluates its body whenever the list does, on every hover
/// change for one, so parsing or searching every visible card's text each time would keep the sidebar busy.
final class TextCache<Value: Sendable>: Sendable {
    /// More texts than the list ever shows (`max_count` cards with a body each); past it the cache starts over.
    private let limit: Int
    private let values = OSAllocatedUnfairLock(initialState: [String: Value]())

    init(limit: Int = 512) {
        self.limit = limit
    }

    var count: Int { values.withLock { $0.count } }

    /// The value for `text`: `make`'s, called once while the text stays among the last `limit` asked for.
    func value(for text: String, make: (String) -> Value) -> Value {
        if let value = values.withLock({ $0[text] }) {
            return value
        }
        let value = make(text)
        values.withLock { values in
            if values.count >= limit {
                values.removeAll(keepingCapacity: true)
            }
            values[text] = value
        }
        return value
    }
}
