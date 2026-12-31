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

    @Test func aBusyPetTriesItsTrickAgainSoon() {
        var brain = PetBrain()
        brain.config.trickMeanInterval = 100
        _ = brain.tick(now: start, input: active, random: { 0.5 })
        #expect(!brain.tick(now: start.addingTimeInterval(101), input: typing, random: { 0.5 }).contains(.trickTime))
        #expect(brain.tick(now: start.addingTimeInterval(110), input: active, random: { 0.5 }).contains(.trickTime))
    }

    @Test func runsToTheRoomierSideAndBack() throws {
        let path = try #require(RunPath(home: 1300, left: 100, right: 1400, speed: 400, ramp: 0.5))
        #expect(path.duration == 7) // twice 1200 points at 400 a second, plus half a second to start and stop each way
        #expect(path.position(at: 0) == .init(x: 1300, facingRight: false, pace: 0))
        #expect(path.position(at: 1.75).x == 700)
        #expect(path.position(at: 1.75).pace == 1)
        #expect(abs(path.position(at: 3.5).x - 100) < 0.001)
        #expect(path.position(at: 5).facingRight)
        #expect(path.position(at: 99).x == 1300)
        #expect(path.position(at: 99).pace == 0)
    }

    @Test func aRunNeverJumps() throws {
        for (home, laps) in [(1300.0, 1), (1300.0, 2), (190.0, 1)] {
            let path = try #require(RunPath(home: home, left: 100, right: 1400, speed: 500, laps: laps))
            var last = path.position(at: 0).x
            for frame in 1...Int(path.duration * 60) + 2 {
                let x = path.position(at: Double(frame) / 60).x
                #expect(abs(x - last) <= 500 / 60 + 0.01)
                #expect(x >= 99.9 && x <= 1400.1)
                last = x
            }
            #expect(abs(last - home) < 0.001)
        }
    }

    @Test func fetchingGoesToOneSpotAndKnowsTheWayHome() throws {
        let path = try #require(RunPath(home: 500, far: 1800, speed: 500))
        #expect(!path.position(at: 1).homeward)
        #expect(path.position(at: 1).facingRight)
        #expect(abs(path.position(at: path.duration / 2).x - 1800) < 0.01)
        #expect(path.position(at: path.duration - 1).homeward)
        #expect(!path.position(at: path.duration - 1).facingRight)
        #expect(PetActivity.fetching.isRun && PetActivity.running.isRun && !PetActivity.presenting.isRun)
    }

    @Test func doesNotRunWithoutRoom() {
        #expect(RunPath(home: 150, left: 100, right: 200, speed: 400) == nil)
    }

    @Test func restingIsNotTheSameAsSilent() {
        var settings = Settings()
        settings.chattiness = .silent
        #expect(settings.isQuiet(at: start))
        #expect(!settings.isResting(at: start))
        settings.quietUntil = start.addingTimeInterval(60)
        #expect(settings.isResting(at: start))
    }
}
