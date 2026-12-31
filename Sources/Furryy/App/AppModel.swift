import AppKit
import Combine
import FurryyCore

/// A speech bubble above a pet.
struct Bubble: Identifiable, Equatable {
    let id = UUID()
    var text: String
    /// Set when the bubble is a reminder waiting for "Done" or "Later".
    var reminderID: UUID?
    var expiresAt: Date?
}

enum HomeSection: String, CaseIterable, Identifiable {
    case pets, adopt, reminders, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pets: "My Pets"
        case .adopt: "Adopt"
        case .reminders: "Reminders"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .pets: "pawprint.fill"
        case .adopt: "heart.fill"
        case .reminders: "bell.fill"
        case .settings: "gearshape.fill"
        }
    }
}

/// The app's single source of truth. Owns saved data, runs each pet's brain twice a
/// second, and decides when pets speak.
@MainActor
final class AppModel: ObservableObject {
    @Published var data: AppData { didSet { if data != oldValue { scheduleSave() } } }
    @Published var homeSection: HomeSection = .pets
    @Published private(set) var activities: [UUID: PetActivity] = [:]
    @Published private(set) var bubbles: [UUID: Bubble] = [:]
    @Published private(set) var hiddenForFullScreen = false
    /// Pets turned to face right while they run.
    @Published private(set) var facingRight: Set<UUID> = []
    /// Pets whose trick buttons are on show because the pointer is over them.
    @Published private(set) var showingControls: Set<UUID> = []
    private var lastTrick: [UUID: PetActivity] = [:]
    /// Moves a pet's window along a run and returns how long it takes. With `offscreen` it runs
    /// right out of sight before it turns back. Set by the window manager.
    var startRun: (UUID, _ offscreen: Bool) -> TimeInterval? = { _, _ in nil }
    private var fetchers: Set<UUID> = []

    let store: DataStore
    /// Pets with their own animations: built into the app, or dropped in the data folder.
    let packs: [PetPack]
    private var brains: [UUID: PetBrain] = [:]
    private var photos: [UUID: NSImage] = [:]
    private var announcedReminders: Set<UUID> = []
    private var timer: Timer?
    private var saveTask: Task<Void, Never>?
    private var tickCount = 0
    /// Developer tool: holds every pet in one activity while pictures are taken.
    var pinnedActivity: PetActivity? { didSet { tick() } }

    init(store: DataStore = DataStore(directory: DataStore.defaultDirectory)) {
        self.store = store
        packs = PetPack.find(in: [
            store.directory.appendingPathComponent("packs", isDirectory: true),
            Bundle.main.resourceURL?.appendingPathComponent("Packs", isDirectory: true),
        ].compactMap { $0 })
        data = store.load()
    }

    // MARK: Lifecycle

    func start() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // A copy of the app that comes with its own pet opens with that pet already home.
        if !data.hasOnboarded, data.pets.isEmpty { packs.forEach { adopt($0) } }
        tick()
    }

    func flush() {
        saveTask?.cancel()
        try? store.save(data)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled, let self else { return }
            try? self.store.save(self.data)
        }
    }

    // MARK: The heartbeat

    private func tick(now: Date = Date()) {
        tickCount += 1
        if tickCount % 4 == 1 {
            let fullScreen = data.settings.hideInFullScreen && FullScreenProbe.frontmostAppIsFullScreen()
            if fullScreen != hiddenForFullScreen { hiddenForFullScreen = fullScreen }
        }

        let input = InputProbe.snapshot()
        let settings = data.settings
        let quiet = settings.isQuiet(at: now) || !petsOnScreen
        var welcomed = false

        for pet in data.pets {
            var brain = brains[pet.id] ?? PetBrain()
            brain.config.reactToTyping = settings.reactToTyping
            brain.config.chatterMeanInterval = quiet ? nil : settings.chattiness.meanInterval
            brain.config.trickMeanInterval = settings.isResting(at: now) || !petsOnScreen || Self.reduceMotion ? nil : settings.trickPace.meanInterval
            let events = brain.tick(now: now, input: input)
            brains[pet.id] = brain
            let activity = pinnedActivity ?? brain.activity
            if activities[pet.id] != activity { activities[pet.id] = activity }

            for event in events {
                switch event {
                case .welcomeBack(let away):
                    if !welcomed, !quiet {
                        say(.welcomeBack(minutesAway: Int(away / 60)), pet: pet)
                        welcomed = true
                    }
                case .chatter:
                    let others = data.pets.filter { $0.id != pet.id }
                    if let other = others.randomElement(), Int.random(in: 0..<3) == 0 {
                        say(.companion(otherName: other.name), pet: pet)
                    } else {
                        say(.chatter(hour: Calendar.current.component(.hour, from: now)), pet: pet)
                    }
                case .trickTime:
                    // Not while someone is choosing a trick, or a reminder is waiting.
                    if !showingControls.contains(pet.id), bubbles[pet.id]?.reminderID == nil { performRandomTrick(pet.id) }
                case .activityChanged:
                    break
                }
            }
        }

        for (petID, bubble) in bubbles {
            if let expires = bubble.expiresAt, now >= expires {
                bubbles[petID] = nil
            } else if let reminderID = bubble.reminderID,
                      !(data.reminders.first { $0.id == reminderID }?.isDue(at: now) ?? false) {
                bubbles[petID] = nil
                announcedReminders.remove(reminderID)
            }
        }
        announceDueReminders(now: now)
    }

    var petsOnScreen: Bool {
        data.settings.petsVisible && !hiddenForFullScreen && !data.pets.isEmpty
    }

    private func announceDueReminders(now: Date) {
        // Reminders were asked for, so they ignore "how talkative", but still respect quiet time.
        let settings = data.settings
        guard petsOnScreen, !settings.isResting(at: now) else { return }
        for reminder in data.reminders where reminder.isDue(at: now) && !announcedReminders.contains(reminder.id) {
            guard let pet = data.pets.first(where: { bubbles[$0.id]?.reminderID == nil }) else { return }
            bubbles[pet.id] = Bubble(
                text: Phrasebook.line(for: .reminder(title: reminder.title), pet: pet),
                reminderID: reminder.id)
            announcedReminders.insert(reminder.id)
            brains[pet.id]?.greet(now: now)
        }
    }

    // MARK: Speaking

    private func say(_ kind: SpeechKind, pet: Pet) {
        show(Phrasebook.line(for: kind, pet: pet), over: pet.id)
    }

    private func show(_ text: String, over petID: UUID) {
        guard !text.isEmpty, bubbles[petID]?.reminderID == nil else { return }
        let seconds = 3 + Double(text.count) * 0.06
        bubbles[petID] = Bubble(text: text, expiresAt: Date().addingTimeInterval(seconds))
    }

    // MARK: Pets

    func pet(_ id: UUID) -> Pet? {
        data.pets.first { $0.id == id }
    }

    func photo(for pet: Pet) -> NSImage? {
        if let cached = photos[pet.id] { return cached }
        guard let url = pack(for: pet)?.posterURL ?? pet.photoFile.map(store.photoURL(named:)) else { return nil }
        let image = NSImage(contentsOf: url)
        photos[pet.id] = image
        return image
    }

    func pack(for pet: Pet) -> PetPack? {
        pet.packID.flatMap { id in packs.first { $0.id == id } }
    }

    func adopt(_ pack: PetPack) {
        let pet = pack.makePet()
        welcome(pet)
        if let hello = pack.manifest.hello { show(hello, over: pet.id) }
    }

    @discardableResult
    func adopt(_ template: PetTemplate, name: String? = nil) -> Pet {
        let pet = template.makePet(named: name)
        welcome(pet)
        return pet
    }

    func adoptPhoto(png: Data, name: String, species: Species, personality: Personality) throws {
        let id = UUID()
        let file = "\(id.uuidString).png"
        try store.savePhoto(png, named: file)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let pet = Pet(
            id: id, name: trimmed.isEmpty ? "Buddy" : trimmed, species: species,
            coat: PetCatalog.photoCoat, personality: personality, photoFile: file)
        welcome(pet)
    }

    private func welcome(_ pet: Pet) {
        data.pets.append(pet)
        data.hasOnboarded = true
        data.settings.petsVisible = true
        var brain = PetBrain()
        brain.greet(now: Date())
        brains[pet.id] = brain
        activities[pet.id] = .greeting
        say(.hello, pet: pet)
    }

    func sendAway(_ petID: UUID) {
        guard let pet = pet(petID) else { return }
        if let file = pet.photoFile { store.deletePhoto(named: file) }
        data.pets.removeAll { $0.id == petID }
        brains[petID] = nil
        photos[petID] = nil
        activities[petID] = nil
        if let reminderID = bubbles[petID]?.reminderID { announcedReminders.remove(reminderID) }
        bubbles[petID] = nil
    }

    func update(_ petID: UUID, _ change: (inout Pet) -> Void) {
        guard let index = data.pets.firstIndex(where: { $0.id == petID }) else { return }
        change(&data.pets[index])
    }

    func stroke(_ petID: UUID) {
        // A pointer still moving after a click must not cut the trick short.
        guard let pet = pet(petID), activities[petID]?.isTrick != true else { return }
        let wasNapping = brains[petID]?.activity == .napping
        brains[petID, default: PetBrain()].pet(now: Date())
        activities[petID] = .petted
        say(wasNapping ? .wokenUp : .petted, pet: pet)
    }

    // MARK: Tricks

    private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Drawn and photo pets can run. Packs do whatever they have clips for.
    func tricks(for pet: Pet) -> [PetActivity] {
        pack(for: pet)?.tricks ?? [.running]
    }

    func performRandomTrick(_ petID: UUID) {
        guard let pet = pet(petID) else { return }
        let all = tricks(for: pet)
        // Never the same one twice running, and zoomies a little more often than the rest.
        let fresh = all.filter { $0 != lastTrick[petID] }
        let choices = fresh.isEmpty ? all : fresh + fresh.filter { $0 == .running }
        if let trick = choices.randomElement() { perform(trick, by: petID) }
    }

    /// One click: wakes a sleeping pet, otherwise a surprise trick. Lets a trick finish first.
    func click(_ petID: UUID) {
        switch activities[petID] {
        case .napping: stroke(petID)
        case let activity? where activity.isTrick: break
        default: performRandomTrick(petID)
        }
    }

    func showControls(_ petID: UUID, _ show: Bool) {
        guard showingControls.contains(petID) != show else { return }
        if show { showingControls.insert(petID) } else { showingControls.remove(petID) }
    }

    func perform(_ trick: PetActivity, by petID: UUID) {
        guard let pet = pet(petID), activities[petID] != .held, activities[petID]?.isRun != true else { return }
        var duration: TimeInterval?
        if trick.isRun {
            guard let run = startRun(petID, trick == .fetching) else { return }
            duration = run
        }
        fetchers.remove(petID)
        if trick == .fetching { fetchers.insert(petID) }
        // It sets off with an empty mouth. The twig comes on the way home.
        let first = trick == .fetching ? .running : trick
        brains[petID, default: PetBrain()].perform(first, now: Date(), duration: duration)
        activities[petID] = first
        lastTrick[petID] = trick
        if !data.settings.isQuiet(at: Date()) { say(.trick(trick), pet: pet) }
    }

    func turn(_ petID: UUID, right: Bool, homeward: Bool = false) {
        if homeward, fetchers.contains(petID), activities[petID] != .fetching {
            brains[petID]?.perform(.fetching, now: Date(), duration: 60) // until the run says it is over
            activities[petID] = .fetching
        }
        if right { facingRight.insert(petID) } else { facingRight.remove(petID) }
    }

    /// The run is over: finished, or interrupted by a click at this spot.
    func runEnded(_ petID: UUID, stoppedAt anchor: CGPoint?) {
        facingRight.remove(petID)
        brains[petID]?.stopTrick()
        let hasTwig = fetchers.remove(petID) != nil && anchor == nil
        if hasTwig, let pet = pet(petID) {
            brains[petID]?.perform(.presenting, now: Date())
            if !data.settings.isQuiet(at: Date()) { say(.trick(.presenting), pet: pet) }
        }
        activities[petID] = brains[petID]?.activity ?? .idle
        if let anchor {
            update(petID) {
                $0.anchorX = anchor.x
                $0.anchorY = anchor.y
            }
        }
    }

    func hold(_ petID: UUID) {
        brains[petID, default: PetBrain()].hold()
        activities[petID] = .held
    }

    func release(_ petID: UUID, at anchor: CGPoint) {
        brains[petID]?.release()
        activities[petID] = brains[petID]?.activity ?? .idle
        update(petID) {
            $0.anchorX = anchor.x
            $0.anchorY = anchor.y
        }
    }

    func isNapping(_ petID: UUID) -> Bool {
        brains[petID]?.activity == .napping
    }

    func toggleNap(_ petID: UUID) {
        if isNapping(petID) {
            stroke(petID)
        } else {
            brains[petID, default: PetBrain()].napNow()
            activities[petID] = .napping
            bubbles[petID] = nil
        }
    }

    // MARK: Quiet

    var isQuietForNow: Bool {
        data.settings.quietUntil.map { Date() < $0 } ?? false
    }

    func setQuietForAnHour(_ quiet: Bool) {
        data.settings.quietUntil = quiet ? Date().addingTimeInterval(3600) : nil
        if quiet { bubbles = bubbles.filter { $0.value.reminderID != nil } }
    }

    // MARK: Reminders

    func completeReminder(_ id: UUID) {
        guard let index = data.reminders.firstIndex(where: { $0.id == id }) else { return }
        data.reminders[index].markDone()
        announcedReminders.remove(id)
        for (petID, bubble) in bubbles where bubble.reminderID == id {
            bubbles[petID] = nil
            if let pet = pet(petID) { say(.reminderDone, pet: pet) }
        }
    }

    func snoozeReminder(_ id: UUID, minutes: Int = 10) {
        guard let index = data.reminders.firstIndex(where: { $0.id == id }) else { return }
        data.reminders[index].snooze(minutes: minutes)
        announcedReminders.remove(id)
        for (petID, bubble) in bubbles where bubble.reminderID == id {
            bubbles[petID] = nil
        }
    }
}
