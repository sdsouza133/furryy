import Foundation
import Testing
@testable import FurryyCore

@Suite("Chat and memory")
struct ChatTests {
    let pet = PetCatalog.templates[0].makePet()

    func context(memories: [String] = [], history: [ChatMessage] = []) -> ChatContext {
        ChatContext(pet: pet, memories: memories, history: history, now: Date(timeIntervalSince1970: 1_800_000_000))
    }

    // MARK: Built-in brain

    @Test func learnsAName() {
        let reply = LocalChatEngine(pick: { _ in 0 }).answer("Hi, my name is sunny.", context: context())
        #expect(reply.newMemories == ["Their name is Sunny"])
        #expect(reply.text.contains("Sunny"))
    }

    @Test func remembersWhatItIsTold() {
        let reply = LocalChatEngine(pick: { _ in 0 }).answer("Remember that the vet is on Friday", context: context())
        #expect(reply.newMemories == ["the vet is on Friday"])
    }

    @Test func picksUpLikes() {
        let reply = LocalChatEngine(pick: { _ in 0 }).answer("I love long walks by the river", context: context())
        #expect(reply.newMemories == ["They love long walks by the river"])
    }

    @Test func recallsMemoriesWhenAsked() {
        let engine = LocalChatEngine(pick: { _ in 0 })
        #expect(engine.answer("What do you remember?", context: context()).text.contains("Nothing yet"))
        let reply = engine.answer("what do you remember about me", context: context(memories: ["Their name is Sunny"]))
        #expect(reply.text.contains("Their name is Sunny"))
        #expect(reply.newMemories.isEmpty)
    }

    @Test func isHonestAboutQuestionsItCannotAnswer() {
        let reply = LocalChatEngine(pick: { _ in 1 }).answer("What is the capital of France?", context: context())
        #expect(reply.text.contains("Claude key"))
    }

    @Test func doesNotMistakeWordsInsideOtherWords() {
        // "this" contains "hi" and "yoga" contains "yo": neither is a greeting.
        let reply = LocalChatEngine(pick: { _ in 1 }).answer("this yoga class was long", context: context())
        #expect(reply.newMemories.isEmpty)
        #expect(!reply.text.contains("Hello"))
    }

    // MARK: Memory book

    @Test func memoriesAreTidiedAndNotDuplicated() {
        var memories: [Memory] = []
        #expect(MemoryBook.add("  Their cat   is called\nLuna ", to: &memories))
        #expect(memories.map(\.text) == ["Their cat is called Luna"])
        #expect(!MemoryBook.add("their cat is called luna", to: &memories))
        #expect(!MemoryBook.add("   ", to: &memories))
        #expect(memories.count == 1)
    }

    @Test func oldestMemoriesDropPastTheLimit() {
        var memories: [Memory] = []
        for index in 1...5 { MemoryBook.add("fact \(index)", to: &memories, limit: 3) }
        #expect(memories.map(\.text) == ["fact 3", "fact 4", "fact 5"])
    }

    // MARK: Claude

    @Test func splitsSpokenTextFromMemoryLines() {
        let reply = ClaudeChatEngine.split("Mrrp. Luna sounds lovely.\nREMEMBER: Their cat is called Luna\nremember: They work from home")
        #expect(reply.text == "Mrrp. Luna sounds lovely.")
        #expect(reply.newMemories == ["Their cat is called Luna", "They work from home"])
    }

    @Test func turnsStartWithTheHumanAndAlternate() {
        let history = [
            ChatMessage(role: .pet, text: "orphan reply"),
            ChatMessage(role: .user, text: "one"),
            ChatMessage(role: .user, text: "two"),
            ChatMessage(role: .pet, text: "three"),
        ]
        let turns = ClaudeChatEngine.messages(history: history, message: "four")
        #expect(turns.map { $0["role"] } == ["user", "assistant", "user"])
        #expect(turns[0]["content"] == "one\ntwo")
        #expect(turns[2]["content"] == "four")
    }

    @Test func requestCarriesTheRightHeadersAndBody() throws {
        let engine = ClaudeChatEngine(apiKey: "test-key", model: "claude-opus-5-6")
        let request = try engine.makeRequest(message: "hello", context: context(memories: ["Their name is Sunny"]))
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "test-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
        let payload = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(body["model"] as? String == "claude-opus-5-6")
        #expect(body["fallbacks"] as? String == "default")
        #expect((body["system"] as? String)?.contains("Their name is Sunny") == true)
        #expect(body["temperature"] == nil)
    }

    @Test func haikuRequestHasNoFallback() throws {
        let request = try ClaudeChatEngine(apiKey: "k", model: "claude-haiku-5-5").makeRequest(message: "hi", context: context())
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == nil)
    }

    private func response(_ status: Int, _ json: String) -> ClaudeChatEngine.Transport {
        { request in
            (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func readsAReply() async throws {
        let json = #"{"stop_reason":"end_turn","content":[{"type":"thinking","thinking":""},{"type":"text","text":"Mrrp! Hello.\nREMEMBER: Their name is Sunny"}]}"#
        let reply = try await ClaudeChatEngine(apiKey: "k", transport: response(200, json)).reply(to: "hi", context: context())
        #expect(reply == ChatReply(text: "Mrrp! Hello.", newMemories: ["Their name is Sunny"]))
    }

    @Test func reportsARefusal() async {
        let json = #"{"stop_reason":"refusal","content":[]}"#
        await #expect(throws: ChatError.refused) {
            try await ClaudeChatEngine(apiKey: "k", transport: response(200, json)).reply(to: "hi", context: context())
        }
    }

    @Test func reportsABadKeyWithoutRetrying() async {
        await #expect(throws: ChatError.invalidKey) {
            try await ClaudeChatEngine(apiKey: "k", transport: response(401, "{}")).reply(to: "hi", context: context())
        }
    }

    @Test func refusesToRunWithoutAKey() async {
        await #expect(throws: ChatError.missingKey) {
            try await ClaudeChatEngine(apiKey: "").reply(to: "hi", context: context())
        }
    }
}
