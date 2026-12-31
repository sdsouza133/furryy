import Foundation

/// What a pet is doing right now. Drives the animation.
public enum PetActivity: String, Sendable, CaseIterable {
    case idle, typing, napping, petted, greeting, held
    case running, rolling, playing, spinning, bowing
    /// Running home with something in its mouth, then putting it down.
    case fetching, presenting

    /// Things a pet does for fun, by itself or when asked.
    public static let tricks: [PetActivity] = [.running, .fetching, .playing, .rolling, .spinning, .bowing]

    public var isTrick: Bool { self == .presenting || Self.tricks.contains(self) }

    /// True while the pet moves across the screen.
    public var isRun: Bool { self == .running || self == .fetching }

    /// How a trick is written in a menu.
    public var trickName: String {
        switch self {
        case .running: "Zoomies"
        case .playing: "Play Ball"
        case .rolling: "Roll Over"
        case .spinning: "Chase Tail"
        case .bowing: "Play Bow"
        case .fetching: "Bring Twig"
        default: displayName.capitalized
        }
    }

    /// Seconds a trick lasts. A run lasts as long as the path the app gives it.
    public var trickDuration: TimeInterval { self == .bowing ? 4.9 : 5.9 }

    public var displayName: String {
        switch self {
        case .idle: "relaxing"
        case .typing: "typing along"
        case .napping: "napping"
        case .petted: "being petted"
        case .greeting: "saying hello"
        case .held: "being carried"
        case .running: "running around"
        case .rolling: "rolling over"
        case .playing: "playing ball"
        case .spinning: "chasing a tail"
        case .bowing: "asking to play"
        case .fetching: "bringing a twig"
        case .presenting: "giving you a twig"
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
    /// A good moment for a trick.
    case trickTime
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
        /// Average seconds between tricks the pet does by itself, or nil for never.
        public var trickMeanInterval: TimeInterval?

        public init() {}
    }

    public var config: Config
    public private(set) var activity: PetActivity = .idle
    private var transientUntil: Date?
    private var awayPeak: TimeInterval = 0
    private var nextChatter: Date?
    private var nextTrick: Date?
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

    /// Does a trick once, then goes back to normal.
    public mutating func perform(_ trick: PetActivity, now: Date, duration: TimeInterval? = nil) {
        guard activity != .held, trick.isTrick else { return }
        forcedNap = false
        activity = trick
        transientUntil = now.addingTimeInterval(duration ?? trick.trickDuration)
    }

    /// Ends a trick early.
    public mutating func stopTrick() {
        guard activity.isTrick else { return }
        activity = .idle
        transientUntil = nil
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

        if Self.isDue(&nextChatter, mean: config.chatterMeanInterval, now: now, random: random), activity == .idle {
            events.append(.chatter)
        }
        if Self.isDue(&nextTrick, mean: config.trickMeanInterval, now: now, random: random) {
            if activity == .idle {
                events.append(.trickTime)
            } else {
                // Busy just now. Try again at the next quiet moment instead of skipping a turn.
                nextTrick = now.addingTimeInterval(8)
            }
        }

        return events
    }

    /// True when a repeating moment has come. Plans the next one, 0.5 to 1.5 times the mean away.
    private static func isDue(_ next: inout Date?, mean: TimeInterval?, now: Date, random: () -> Double) -> Bool {
        guard let mean else {
            next = nil
            return false
        }
        let due = next.map { now >= $0 } ?? false
        if next == nil || due { next = now.addingTimeInterval(mean * (0.5 + random())) }
        return due
    }
}
