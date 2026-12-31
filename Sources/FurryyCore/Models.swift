import Foundation

/// The kind of animal a pet is drawn as.
public enum Species: String, Codable, CaseIterable, Sendable {
    case cat, dog, rabbit, bird, fox, bear

    public var displayName: String { rawValue.capitalized }

    /// A little noise the pet makes, used in speech.
    public var sound: String {
        switch self {
        case .cat: "mrrp"
        case .dog: "woof"
        case .rabbit: "thump"
        case .bird: "chirp"
        case .fox: "yip"
        case .bear: "hrmm"
        }
    }
}

/// How a pet talks.
public enum Personality: String, Codable, CaseIterable, Sendable {
    case gentle, playful, sleepy, sassy

    public var displayName: String { rawValue.capitalized }

    public var blurb: String {
        switch self {
        case .gentle: "Soft-spoken and kind"
        case .playful: "Bouncy and curious"
        case .sleepy: "Always five minutes from a nap"
        case .sassy: "Loves you, will not admit it"
        }
    }
}

/// Fur and feather colours, stored as hex strings so they save cleanly.
public struct Coat: Codable, Equatable, Sendable {
    public var base: String
    public var belly: String
    public var accent: String
    public var inner: String
    public var striped: Bool

    public init(base: String, belly: String, accent: String, inner: String = "F6B8BE", striped: Bool = false) {
        self.base = base
        self.belly = belly
        self.accent = accent
        self.inner = inner
        self.striped = striped
    }
}

/// A pet living on the desktop.
public struct Pet: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var species: Species
    public var coat: Coat
    public var personality: Personality
    /// File name of the cut-out photo inside the data folder, for pets made from a photo.
    public var photoFile: String?
    /// Name of the video pack this pet is played from, for pets with their own animations.
    public var packID: String?
    /// Size multiplier, 0.6 to 1.6.
    public var scale: Double
    /// Where the pet's feet are on screen (bottom centre), in screen points.
    public var anchorX: Double?
    public var anchorY: Double?
    public var adoptedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        species: Species,
        coat: Coat,
        personality: Personality,
        photoFile: String? = nil,
        scale: Double = 1,
        adoptedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.species = species
        self.coat = coat
        self.personality = personality
        self.photoFile = photoFile
        self.scale = scale
        self.adoptedAt = adoptedAt
    }

    public static let scaleRange: ClosedRange<Double> = 0.6...1.6
}

/// How often a pet speaks up by itself.
public enum Chattiness: String, Codable, CaseIterable, Sendable {
    case silent, calm, chatty

    public var displayName: String { rawValue.capitalized }

    /// Average seconds between unprompted lines, or nil for never.
    public var meanInterval: TimeInterval? {
        switch self {
        case .silent: nil
        case .calm: 900
        case .chatty: 240
        }
    }
}

/// How often a pet does tricks by itself.
public enum TrickPace: String, Codable, CaseIterable, Sendable {
    case never, sometimes, often

    public var displayName: String { rawValue.capitalized }

    /// Average seconds between tricks, or nil for never.
    public var meanInterval: TimeInterval? {
        switch self {
        case .never: nil
        case .sometimes: 90
        case .often: 40
        }
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var chattiness: Chattiness = .calm
    public var quietHours = QuietHours()
    /// Until this moment the pets stay silent ("quiet for an hour").
    public var quietUntil: Date?
    public var hideInFullScreen = true
    public var reactToTyping = true
    public var petsVisible = true
    public var trickPace: TrickPace = .sometimes

    public init() {}

    // Decode field by field so files saved by older versions keep loading.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        chattiness = try c.decodeIfPresent(Chattiness.self, forKey: .chattiness) ?? d.chattiness
        quietHours = try c.decodeIfPresent(QuietHours.self, forKey: .quietHours) ?? d.quietHours
        quietUntil = try c.decodeIfPresent(Date.self, forKey: .quietUntil)
        hideInFullScreen = try c.decodeIfPresent(Bool.self, forKey: .hideInFullScreen) ?? d.hideInFullScreen
        reactToTyping = try c.decodeIfPresent(Bool.self, forKey: .reactToTyping) ?? d.reactToTyping
        petsVisible = try c.decodeIfPresent(Bool.self, forKey: .petsVisible) ?? d.petsVisible
        trickPace = try c.decodeIfPresent(TrickPace.self, forKey: .trickPace) ?? d.trickPace
    }

    /// True when pets should not speak unprompted right now.
    public func isQuiet(at date: Date, calendar: Calendar = .current) -> Bool {
        chattiness == .silent || isResting(at: date, calendar: calendar)
    }

    /// True during quiet hours and "quiet for an hour".
    public func isResting(at date: Date, calendar: Calendar = .current) -> Bool {
        if let quietUntil, date < quietUntil { return true }
        return quietHours.contains(date, calendar: calendar)
    }
}

/// Everything the app saves to disk.
public struct AppData: Codable, Equatable, Sendable {

    public var pets: [Pet] = []
    public var reminders: [Reminder] = []
    public var settings = Settings()
    public var hasOnboarded = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pets = try c.decodeIfPresent([Pet].self, forKey: .pets) ?? []
        reminders = try c.decodeIfPresent([Reminder].self, forKey: .reminders) ?? []
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        hasOnboarded = try c.decodeIfPresent(Bool.self, forKey: .hasOnboarded) ?? false
    }
}
