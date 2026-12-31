import Foundation

/// What a pet is doing right now. Drives the animation.
public enum PetActivity: String, Sendable, CaseIterable {
    case idle, typing, napping, petted, greeting, held

    public var displayName: String {
        switch self {
        case .idle: "relaxing"
        case .typing: "typing along"
        case .napping: "napping"
        case .petted: "being petted"
        case .greeting: "saying hello"
        case .held: "being carried"
        }
    }
}

/// How long ago the human last touched the keyboard or anything at all.
/// The app only ever knows these two numbers, never which keys were pressed.
public struct InputSnapshot: Equatable, Sendable {
    public var secondsSinceKey: TimeInterval
    public var secondsSinceInput: TimeInterval

    public init(secondsSinceKey: TimeInterval, secondsSinceInput: TimeInterval) {
        self.secondsSinceKey = secondsSinceKey
        self.secondsSinceInput = secondsSinceInput
    }
}

public enum BrainEvent: Equatable, Sendable {
    case activityChanged(PetActivity)
    /// The human came back after being away this many seconds.
    case welcomeBack(away: TimeInterval)
    /// A good moment for an unprompted line.
    case chatter
}

/// A small state machine that decides what one pet does. Pure and deterministic:
/// time and randomness are passed in, so it can be tested without a clock.
public struct PetBrain: Sendable {
    public struct Config: Equatable, Sendable {
        public var napAfter: TimeInterval = 150
        public var awayAfter: TimeInterval = 300
        public var typingWindow: TimeInterval = 1.2
        public var pettedDuration: TimeInterval = 2.6
        public var greetingDuration: TimeInterval = 3
        public var reactToTyping = true
        public var chatterMeanInterval: TimeInterval?

        public init() {}
    }

    public var config: Config
    public private(set) var activity: PetActivity = .idle
    private var transientUntil: Date?
    private var awayPeak: TimeInterval = 0
    private var nextChatter: Date?
    private var forcedNap = false

    public init(config: Config = Config()) {
        self.config = config
    }

    /// The human stroked or clicked the pet. Wakes it if it was napping.
    public mutating func pet(now: Date) {
        guard activity != .held else { return }
        forcedNap = false
        activity = .petted
        transientUntil = now.addingTimeInterval(config.pettedDuration)
    }

    public mutating func greet(now: Date) {
        guard activity != .held else { return }
        forcedNap = false
        activity = .greeting
        transientUntil = now.addingTimeInterval(config.greetingDuration)
    }

    /// The human picked the pet up to move it.
    public mutating func hold() {
        activity = .held
        transientUntil = nil
    }

    public mutating func release() {
        guard activity == .held else { return }
        activity = .idle
    }

    /// Ask the pet to nap until it is petted or the human returns from a break.
    public mutating func napNow() {
        forcedNap = true
        transientUntil = nil
        if activity != .held { activity = .napping }
    }

    public var isNappingOnRequest: Bool { forcedNap }

    public mutating func tick(
        now: Date,
        input: InputSnapshot,
        random: () -> Double = { Double.random(in: 0..<1) }
    ) -> [BrainEvent] {
        var events: [BrainEvent] = []
        let before = activity

        if input.secondsSinceInput >= config.awayAfter {
            awayPeak = max(awayPeak, input.secondsSinceInput)
        } else if awayPeak > 0 {
            events.append(.welcomeBack(away: awayPeak))
            awayPeak = 0
            greet(now: now)
        }

        if activity != .held {
            if let until = transientUntil, now < until {
                // Keep playing the petted or greeting animation.
            } else {
                transientUntil = nil
                if forcedNap || input.secondsSinceInput >= config.napAfter {
                    activity = .napping
                } else if config.reactToTyping, input.secondsSinceKey <= config.typingWindow {
                    activity = .typing
                } else {
                    activity = .idle
                }
            }
        }

        if activity != before {
            events.append(.activityChanged(activity))
        }

        if let mean = config.chatterMeanInterval {
            if let due = nextChatter {
                if now >= due {
                    if activity == .idle { events.append(.chatter) }
                    nextChatter = now.addingTimeInterval(mean * (0.5 + random()))
                }
            } else {
                nextChatter = now.addingTimeInterval(mean * (0.5 + random()))
            }
        } else {
            nextChatter = nil
        }

        return events
    }
}
