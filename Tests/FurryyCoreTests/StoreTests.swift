import Foundation
import Testing
@testable import FurryyCore

@Suite("Saving and loading")
struct StoreTests {
    func scratchStore() -> DataStore {
        DataStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("furryy-tests-\(UUID().uuidString)", isDirectory: true))
    }

    @Test func startsFreshWhenNothingIsSaved() {
        #expect(scratchStore().load() == AppData())
    }

    @Test func roundTripsEverything() throws {
        let store = scratchStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }

        var data = AppData()
        var pet = PetCatalog.templates[1].makePet(named: "Whiskers")
        pet.adoptedAt = Date(timeIntervalSince1970: 1_800_000_000) // saved to the second
        pet.anchorX = 400
        pet.anchorY = 20
        data.pets = [pet]
        data.reminders = [Reminder(kind: .vet, schedule: .weekly(weekday: 6, minuteOfDay: 900), createdAt: Date(timeIntervalSince1970: 1_800_000_000))]
        data.settings.chattiness = .chatty
        data.settings.quietHours.enabled = true
        data.hasOnboarded = true

        try store.save(data)
        #expect(store.load() == data)
    }

    @Test func aDamagedFileIsSetAsideNotDeleted() throws {
        let store = scratchStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.stateURL)

        #expect(store.load() == AppData())
        let files = try FileManager.default.contentsOfDirectory(atPath: store.directory.path)
        #expect(files.contains { $0.hasPrefix("state.damaged-") })
    }

    @Test func olderFilesWithMissingFieldsStillLoad() throws {
        let store = scratchStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data(#"{"settings":{"chattiness":"chatty"}}"#.utf8).write(to: store.stateURL)

        let data = store.load()
        #expect(data.settings.chattiness == .chatty)
        #expect(data.settings.hideInFullScreen)
        #expect(data.pets.isEmpty)
    }

    @Test func filesFromVersionsWithChatStillLoad() throws {
        let store = scratchStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let old = #"{"hasOnboarded":true,"memories":[{"text":"x"}],"chats":{"a":[]},"settings":{"useClaude":true,"chattiness":"chatty"}}"#
        try Data(old.utf8).write(to: store.stateURL)
        let data = store.load()
        #expect(data.hasOnboarded)
        #expect(data.settings.chattiness == .chatty)
        #expect(data.settings.trickPace == .sometimes)
    }

    @Test func photoNamesCannotEscapeThePhotosFolder() {
        let store = scratchStore()
        #expect(store.photoURL(named: "../../secret.png").deletingLastPathComponent().path == store.photosDirectory.path)
    }

    @Test func catalogIsWellFormed() {
        let ids = PetCatalog.templates.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(Set(PetCatalog.templates.map(\.species)) == Set(Species.allCases))
        #expect(PetCatalog.templates[0].makePet(named: "  ").name == PetCatalog.templates[0].name)
    }

    @Test func everySpeechMomentHasALine() {
        let kinds: [SpeechKind] = [
            .hello, .welcomeBack(minutesAway: 5), .welcomeBack(minutesAway: 90), .petted, .chatter(hour: 9),
            .chatter(hour: 23), .companion(otherName: "Miso"), .reminder(title: "Drink some water"), .reminderDone, .wokenUp,
        ] + (PetActivity.tricks + [.presenting]).map(SpeechKind.trick) + [
        ]
        for template in PetCatalog.templates {
            for kind in kinds {
                #expect(!Phrasebook.line(for: kind, pet: template.makePet(), pick: { $0 - 1 }).isEmpty)
            }
        }
    }
}
