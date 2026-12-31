import Foundation

/// What a chat engine knows when it answers.
public struct ChatContext: Sendable {
    public var pet: Pet
    public var memories: [String]
    /// Earlier messages, oldest first. Does not include the message being answered.
    public var history: [ChatMessage]
    public var now: Date

    public init(pet: Pet, memories: [String], history: [ChatMessage], now: Date = Date()) {
        self.pet = pet
        self.memories = memories
        self.history = history
        self.now = now
    }
}

public struct ChatReply: Equatable, Sendable {
    public var text: String
    /// New facts about the human worth keeping.
    public var newMemories: [String]

    public init(text: String, newMemories: [String] = []) {
        self.text = text
        self.newMemories = newMemories
    }
}

public protocol ChatEngine: Sendable {
    func reply(to message: String, context: ChatContext) async throws -> ChatReply
}

public enum ChatError: Error, Equatable, LocalizedError {
    case missingKey
    case invalidKey
    case rateLimited
    case refused
    case emptyReply
    case server(status: Int, message: String)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .missingKey: "No Claude API key is saved. Add one in Settings."
        case .invalidKey: "Claude rejected the API key. Check it in Settings."
        case .rateLimited: "Claude is busy or the account hit its limit. Try again in a moment."
        case .refused: "Claude declined to answer that."
        case .emptyReply: "Claude sent back an empty reply."
        case .server(let status, let message): "Claude returned an error (\(status)): \(message)"
        case .network(let message): "Could not reach Claude: \(message)"
        }
    }
}

/// The built-in brain. Works offline, costs nothing, and is honest about being simple.
/// It picks up plain statements ("my name is…", "I love…", "remember that…") as memories.
public struct LocalChatEngine: ChatEngine {
    private let pick: @Sendable (Int) -> Int

    public init(pick: @escaping @Sendable (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.pick = pick
    }

    public func reply(to message: String, context: ChatContext) async throws -> ChatReply {
        answer(message, context: context)
    }

    public func answer(_ message: String, context: ChatContext) -> ChatReply {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        let pet = context.pet
        let sound = pet.species.sound.capitalized

        if let name = capture(after: ["my name is ", "call me ", "my name's "], in: text) {
            return ChatReply(text: "\(name)! \(sound). I'll remember that.", newMemories: ["Their name is \(name)"])
        }
        if lower.contains("what do you remember") || lower.contains("what do you know about me") {
            guard !context.memories.isEmpty else {
                return ChatReply(text: "Nothing yet. Tell me something about you and I'll keep it.")
            }
            let recent = context.memories.suffix(4).joined(separator: ". ")
            return ChatReply(text: "I remember this: \(recent).")
        }
        // A question such as "do you remember my name?" is not something to store.
        if !lower.contains("do you remember"), !lower.hasSuffix("?"),
           let fact = capture(after: ["remember that ", "remember: ", "remember "], in: text, wholeRest: true) {
            return ChatReply(text: choose(["Got it. I'll keep that safe.", "Stored in my little head.", "\(sound). I won't forget."]), newMemories: [fact])
        }
        for (verb, stored) in [("i love ", "love"), ("i like ", "like"), ("i hate ", "hate"), ("i'm afraid of ", "are afraid of")] {
            if let thing = capture(after: [verb], in: text, wholeRest: true) {
                let reaction = stored == "hate" || stored == "are afraid of" ? "Noted. I'll keep it away from you." : "Ooh. Good taste."
                return ChatReply(text: reaction, newMemories: ["They \(stored) \(thing)"])
            }
        }
        if let thing = capture(after: ["my favourite ", "my favorite "], in: text, wholeRest: true) {
            return ChatReply(text: "I'll remember your favourite.", newMemories: ["Their favourite \(thing)"])
        }
        if matches(lower, any: ["hello", "hi", "hey", "good morning", "good evening", "yo"]) {
            return ChatReply(text: choose(["\(sound)! Hello.", "Hi. I was hoping you'd say something.", "Hello, you."]))
        }
        if lower.contains("how are you") {
            return ChatReply(text: choose(["Cosy. This is a good desk.", "Happy. You're here.", "A bit sleepy. The good kind."]))
        }
        if matches(lower, any: ["sad", "tired", "stressed", "anxious", "exhausted", "lonely", "rough day", "bad day"]) {
            return ChatReply(text: choose([
                "That sounds heavy. I'm right here. Pet me if it helps.",
                "Come sit a minute. You don't have to fix it all today.",
                "I'm sorry. Water, a stretch, and I'll stay close.",
            ]))
        }
        if matches(lower, any: ["thank", "good \(pet.species.rawValue)", "love you", "good boy", "good girl"]) {
            return ChatReply(text: choose(["\(sound)!", "I love you too.", "You're my favourite human."]))
        }
        if lower.hasSuffix("?") {
            return ChatReply(text: "I'm only a small \(pet.species.rawValue) right now. Add a Claude key in Settings and I'll have real answers.")
        }
        if let memory = context.memories.last, pick(3) == 0 {
            return ChatReply(text: "\(sound). That reminds me: \(memory.lowercased()).")
        }
        return ChatReply(text: choose(["\(sound). Tell me more.", "I'm listening.", "Mm-hm. Go on.", "I like when you talk to me."]))
    }

    private func choose(_ options: [String]) -> String {
        options[min(max(0, pick(options.count)), options.count - 1)]
    }

    private func matches(_ lower: String, any words: [String]) -> Bool {
        let tokens = Set(lower.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
        return words.contains { word in
            word.contains(" ") ? lower.contains(word) : tokens.contains(word)
        }
    }

    /// Finds text following one of the prefixes. By default returns the first word or two (a name);
    /// with `wholeRest` returns the rest of the sentence.
    private func capture(after prefixes: [String], in text: String, wholeRest: Bool = false) -> String? {
        let lower = text.lowercased()
        for prefix in prefixes {
            guard let range = lower.range(of: prefix),
                  range.lowerBound == lower.startIndex || !lower[lower.index(before: range.lowerBound)].isLetter
            else { continue }
            let offset = lower.distance(from: lower.startIndex, to: range.upperBound)
            var rest = String(text.dropFirst(offset))
            rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,\n"))
            guard !rest.isEmpty else { continue }
            if wholeRest { return rest }
            let name = rest.components(separatedBy: CharacterSet(charactersIn: " ,.!?")).first ?? rest
            return name.isEmpty ? nil : name.prefix(1).uppercased() + name.dropFirst()
        }
        return nil
    }
}
