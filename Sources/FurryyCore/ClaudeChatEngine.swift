import Foundation

/// Chat through the Claude Messages API, using the person's own API key.
/// Swift has no official Anthropic SDK, so this is a small raw-HTTP client.
public struct ClaudeChatEngine: ChatEngine {
    public static let defaultModel = "claude-opus-5-6"
    public static let models: [(id: String, label: String)] = [
        ("claude-opus-5-6", "Claude Opus 5.6 (smartest)"),
        ("claude-sonnet-5-6", "Claude Sonnet 5.6 (balanced)"),
        ("claude-haiku-5-5", "Claude Haiku 5.5 (fastest, cheapest)"),
    ]
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"
    static let memoryPrefix = "REMEMBER:"
    static let historyWindow = 16

    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    private let apiKey: String
    private let model: String
    private let transport: Transport

    public init(apiKey: String, model: String = ClaudeChatEngine.defaultModel, transport: Transport? = nil) {
        self.apiKey = apiKey
        self.model = model
        self.transport = transport ?? { request in
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ChatError.network("Unexpected response")
            }
            return (data, http)
        }
    }

    public func reply(to message: String, context: ChatContext) async throws -> ChatReply {
        guard !apiKey.isEmpty else { throw ChatError.missingKey }
        let request = try makeRequest(message: message, context: context)

        var lastError: ChatError = .emptyReply
        for attempt in 0..<2 {
            if attempt > 0 { try await Task.sleep(nanoseconds: 1_200_000_000) }
            let data: Data
            let http: HTTPURLResponse
            do {
                (data, http) = try await transport(request)
            } catch let error as ChatError {
                throw error
            } catch {
                throw ChatError.network(error.localizedDescription)
            }
            switch http.statusCode {
            case 200:
                return try Self.parse(data)
            case 401, 403:
                throw ChatError.invalidKey
            case 429, 500...599:
                lastError = http.statusCode == 429 ? .rateLimited : .server(status: http.statusCode, message: Self.errorMessage(data))
            default:
                throw ChatError.server(status: http.statusCode, message: Self.errorMessage(data))
            }
        }
        throw lastError
    }

    func makeRequest(message: String, context: ChatContext) throws -> URLRequest {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": model,
            "max_tokens": 4096,
            "system": Self.systemPrompt(context: context),
            "messages": Self.messages(history: context.history, message: message),
            // A pet's reply is small talk: keep thinking light so it answers quickly.
            "output_config": ["effort": "low"],
        ]
        // If a safety check declines on Opus or Sonnet, let the API retry on a fallback model
        // inside the same call. Haiku has no server-side fallback.
        if model.hasPrefix("claude-opus") || model.hasPrefix("claude-sonnet") {
            request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func systemPrompt(context: ChatContext) -> String {
        let pet = context.pet
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        var prompt = """
        You are \(pet.name), a small \(pet.species.rawValue) who lives on your human's Mac desktop as a \
        companion. Your personality: \(pet.personality.rawValue) (\(pet.personality.blurb.lowercased())).

        Speak as \(pet.name), in first person, in plain warm words. Keep replies to one to three short \
        sentences; you are a pet in a small speech bubble, not an essay writer. No markdown, no lists, \
        no emoji. An occasional "\(pet.species.sound)" is welcome. If the human asks a real question, give a \
        correct, useful answer in the same short, kind voice. If they seem low, be comforting rather than \
        clever. Never claim to have done something on their computer; you can only talk.

        It is \(formatter.string(from: context.now)) for your human.
        """
        if context.memories.isEmpty {
            prompt += "\n\nYou do not remember anything about your human yet."
        } else {
            prompt += "\n\nWhat you remember about your human. Bring these up only when it fits:\n"
            prompt += context.memories.map { "- \($0)" }.joined(separator: "\n")
        }
        prompt += """


        Memory: when the human shares a lasting fact about themselves or their real pets (a name, a \
        preference, a routine, an important date), add a final line for each new fact, at most two, in \
        this exact form:
        \(memoryPrefix) <the fact, in third person, under 20 words>
        Do this only for facts worth keeping for months, never for small talk or things you already \
        remember. The human does not see these lines.
        """
        return prompt
    }

    /// Builds the turn list: the last few messages, starting with a user turn, roles alternating.
    static func messages(history: [ChatMessage], message: String) -> [[String: String]] {
        var turns: [(role: String, text: String)] = []
        for item in history.suffix(historyWindow) {
            let role = item.role == .user ? "user" : "assistant"
            if turns.isEmpty && role == "assistant" { continue }
            if let last = turns.last, last.role == role {
                turns[turns.count - 1].text += "\n" + item.text
            } else {
                turns.append((role, item.text))
            }
        }
        if let last = turns.last, last.role == "user" {
            turns[turns.count - 1].text += "\n" + message
        } else {
            turns.append(("user", message))
        }
        return turns.map { ["role": $0.role, "content": $0.text] }
    }

    static func parse(_ data: Data) throws -> ChatReply {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ChatError.emptyReply
        }
        // Check why the model stopped before reading the content.
        if json["stop_reason"] as? String == "refusal" { throw ChatError.refused }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n")
        let reply = split(text)
        guard !reply.text.isEmpty else { throw ChatError.emptyReply }
        return reply
    }

    /// Separates what the pet says from the memory lines it added.
    static func split(_ raw: String) -> ChatReply {
        var spoken: [String] = []
        var memories: [String] = []
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.uppercased().hasPrefix(memoryPrefix) {
                let fact = String(trimmed.dropFirst(memoryPrefix.count))
                if let clean = MemoryBook.normalize(fact) { memories.append(clean) }
            } else if !trimmed.isEmpty {
                spoken.append(trimmed)
            }
        }
        return ChatReply(text: spoken.joined(separator: " "), newMemories: Array(memories.prefix(2)))
    }

    static func errorMessage(_ data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = json["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return "Unknown error"
    }
}
