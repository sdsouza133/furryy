import Foundation
import Testing
@testable import FurryyCore

@Suite("Pet brain")
struct PetBrainTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let active = InputSnapshot(secondsSinceKey: 30, secondsSinceInput: 5)

    @Test func idlesWhenNothingHappens() {
        var brain = PetBrain()
        #expect(brain.tick(now: start, input: active).isEmpty)
        #expect(brain.activity == .idle)
    }

    @Test func typesAlongWhileKeysArePressed() {
        var brain = PetBrain()
        let typing = InputSnapshot(secondsSinceKey: 0.2, secondsSinceInput: 0.2)
        #expect(brain.tick(now: start, input: typing) == [.activityChanged(.typing)])
        _ = brain.tick(now: start.addingTimeInterval(5), input: active)
        #expect(brain.activity == .idle)
    }

    @Test func ignoresTypingWhenTurnedOff() {
        var brain = PetBrain()
        brain.config.reactToTyping = false
        _ = brain.tick(now: start, input: InputSnapshot(secondsSinceKey: 0.1, secondsSinceInput: 0.1))
        #expect(brain.activity == .idle)
    }

    @Test func napsAfterTheHumanGoesQuiet() {
        var brain = PetBrain()
        _ = brain.tick(now: start, input: InputSnapshot(secondsSinceKey: 200, secondsSinceInput: 200))
        #expect(brain.activity == .napping)
    }

    @Test func greetsWhenTheHumanComesBack() {
        var brain = PetBrain()
        _ = brain.tick(now: start, input: InputSnapshot(secondsSinceKey: 900, secondsSinceInput: 900))
        let events = brain.tick(now: start.addingTimeInterval(1), input: InputSnapshot(secondsSinceKey: 901, secondsSinceInput: 0.5))
        #expect(events.contains(.welcomeBack(away: 900)))
        #expect(brain.activity == .greeting)
        // The greeting ends by itself.
        _ = brain.tick(now: start.addingTimeInterval(10), input: active)
        #expect(brain.activity == .idle)
    }

    @Test func aShortPauseIsNotAWelcomeBack() {
        var brain = PetBrain()
        _ = brain.tick(now: start, input: InputSnapshot(secondsSinceKey: 200, secondsSinceInput: 200))
        let events = brain.tick(now: start.addingTimeInterval(1), input: active)
        #expect(!events.contains { if case .welcomeBack = $0 { true } else { false } })
    }

    @Test func pettingIsTemporaryAndWakesANap() {
        var brain = PetBrain()
        brain.napNow()
        #expect(brain.activity == .napping)
        brain.pet(now: start)
        #expect(brain.activity == .petted)
        _ = brain.tick(now: start.addingTimeInterval(1), input: active)
        #expect(brain.activity == .petted)
        _ = brain.tick(now: start.addingTimeInterval(4), input: active)
        #expect(brain.activity == .idle)
    }

    @Test func aRequestedNapLastsWhileTheHumanWorks() {
        var brain = PetBrain()
        brain.napNow()
        _ = brain.tick(now: start, input: InputSnapshot(secondsSinceKey: 0.1, secondsSinceInput: 0.1))
        #expect(brain.activity == .napping)
    }

    @Test func beingCarriedOverridesEverything() {
        var brain = PetBrain()
        brain.hold()
        brain.pet(now: start)
        _ = brain.tick(now: start, input: InputSnapshot(secondsSinceKey: 0.1, secondsSinceInput: 0.1))
        #expect(brain.activity == .held)
        brain.release()
        #expect(brain.activity == .idle)
    }

    @Test func chatsOnlyWhenIdleAndOnlyWhenAllowed() {
        var brain = PetBrain()
        #expect(brain.tick(now: start, input: active, random: { 0.5 }).isEmpty)

        brain.config.chatterMeanInterval = 100
        _ = brain.tick(now: start, input: active, random: { 0.5 }) // schedules the first line at +100s
        #expect(brain.tick(now: start.addingTimeInterval(50), input: active, random: { 0.5 }).isEmpty)
        #expect(brain.tick(now: start.addingTimeInterval(101), input: active, random: { 0.5 }) == [.chatter])
        // While typing, the pet keeps quiet.
        let typing = InputSnapshot(secondsSinceKey: 0.1, secondsSinceInput: 0.1)
        let events = brain.tick(now: start.addingTimeInterval(300), input: typing, random: { 0.5 })
        #expect(!events.contains(.chatter))
    }
}
