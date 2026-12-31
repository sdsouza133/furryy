import Foundation

/// Rules for what goes into a pet's memory.
public enum MemoryBook {
    public static let maxLength = 200

    /// Tidies a fact: one line, single spaces, capped length. Returns nil if nothing is left.
    public static func normalize(_ text: String) -> String? {
        let collapsed = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(maxLength))
    }

    /// Adds a fact unless the pet already knows it. Drops the oldest facts past the limit.
    /// Returns true if something new was stored.
    @discardableResult
    public static func add(
        _ text: String,
        to memories: inout [Memory],
        limit: Int = AppData.memoryLimit,
        now: Date = Date()
    ) -> Bool {
        guard let fact = normalize(text) else { return false }
        let key = fact.lowercased()
        guard !memories.contains(where: { $0.text.lowercased() == key }) else { return false }
        memories.append(Memory(text: fact, createdAt: now))
        if memories.count > limit {
            memories.removeFirst(memories.count - limit)
        }
        return true
    }
}
