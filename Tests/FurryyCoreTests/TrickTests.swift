import Foundation
import Testing
@testable import FurryyCore

@Suite("Tricks")
struct TrickTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let active = InputSnapshot(secondsSinceKey: 30, secondsSinceInput: 5)
    let typing = InputSnapshot(secondsSinceKey: 0.1, secondsSinceInput: 0.1)

    @Test func aTrickPlaysOnceEvenWhileTheHumanTypes() {
        var brain = PetBrain()
        brain.perform(.rolling, now: start)
        _ = brain.tick(now: start.addingTimeInterval(3), input: typing)
        #expect(brain.activity == .rolling)
        _ = brain.tick(now: start.addingTimeInterval(6), input: active)
        #expect(brain.activity == .idle)
    }

    @Test func onlyTricksCanBePerformedAndNotWhileCarried() {
        var brain = PetBrain()
        brain.perform(.typing, now: start)
        #expect(brain.activity == .idle)
        brain.hold()
        brain.perform(.spinning, now: start)
        #expect(brain.activity == .held)
    }

    @Test func aRunCanBeStoppedEarly() {
        var brain = PetBrain()
        brain.perform(.running, now: start, duration: 60)
        brain.stopTrick()
        #expect(brain.activity == .idle)
        _ = brain.tick(now: start.addingTimeInterval(1), input: active)
        #expect(brain.activity == .idle)
    }

    @Test func tricksComeByThemselvesOnlyWhenIdleAndAllowed() {
        var brain = PetBrain()
        brain.config.trickMeanInterval = 100
        _ = brain.tick(now: start, input: active, random: { 0.5 })
        #expect(brain.tick(now: start.addingTimeInterval(101), input: active, random: { 0.5 }).contains(.trickTime))
        #expect(!brain.tick(now: start.addingTimeInterval(300), input: typing, random: { 0.5 }).contains(.trickTime))
        brain.config.trickMeanInterval = nil
        #expect(!brain.tick(now: start.addingTimeInterval(900), input: active, random: { 0.5 }).contains(.trickTime))
    }

    @Test func runsToTheRoomierSideAndBack() throws {
        let path = try #require(RunPath(home: 1300, left: 100, right: 1400, speed: 400))
        #expect(path.duration == 6)
        #expect(path.position(at: 0).x == 1300)
        #expect(!path.position(at: 1).facingRight)
        #expect(path.position(at: 3).x == 100)
        #expect(path.position(at: 4).facingRight)
        #expect(path.position(at: 99).x == 1300)
    }

    @Test func doesNotRunWithoutRoom() {
        #expect(RunPath(home: 150, left: 100, right: 200, speed: 400) == nil)
    }
}
