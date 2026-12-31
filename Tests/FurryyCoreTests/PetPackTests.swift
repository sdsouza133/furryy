import Foundation
import Testing
@testable import FurryyCore

@Suite("Pet packs")
struct PetPackTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("furryy-packs-\(UUID().uuidString)", isDirectory: true)

    /// Writes a pack folder holding empty clips with the given names.
    @discardableResult
    func makePack(_ id: String, in folder: String = "a", clips: [String] = ["idle"], json: String? = nil) throws -> URL {
        let url = root.appendingPathComponent(folder).appendingPathComponent(id)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let manifest = json ?? #"{"name":"Rex","species":"dog","personality":"playful","tagline":"A good boy","hello":"Hi!"}"#
        try Data(manifest.utf8).write(to: url.appendingPathComponent("pack.json"))
        for clip in clips { try Data().write(to: url.appendingPathComponent("\(clip).mov")) }
        return url
    }

    @Test func readsAPackAndMakesItsPet() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let pack = try #require(PetPack(folder: makePack("rex")))
        #expect(pack.manifest.hello == "Hi!")
        let pet = pack.makePet()
        #expect(pet.name == "Rex")
        #expect(pet.species == .dog)
        #expect(pet.packID == "rex")
    }

    @Test func missingClipsFallBackToIdle() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let pack = try #require(PetPack(folder: makePack("rex", clips: ["idle", "napping"])))
        #expect(pack.clipURL(for: .napping).lastPathComponent == "napping.mov")
        #expect(pack.clipURL(for: .typing).lastPathComponent == "idle.mov")
    }

    @Test func fetchingNeedsAllThreeOfItsClips() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let half = try #require(PetPack(folder: makePack("half", clips: ["idle", "running", "fetching", "rolling"])))
        #expect(half.tricks == [.running, .rolling])
        let whole = try #require(PetPack(folder: makePack("whole", clips: ["idle", "running", "fetching", "presenting"])))
        #expect(whole.tricks == [.running, .fetching])
    }

    @Test func skipsFoldersThatAreNotPacks() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makePack("no-idle", clips: ["typing"])
        try makePack("bad-json", json: "{")
        try makePack("rex")
        #expect(PetPack.find(in: [root.appendingPathComponent("a")]).map(\.id) == ["rex"])
        #expect(PetPack.find(in: [root.appendingPathComponent("missing")]).isEmpty)
    }

    @Test func theFirstFolderWins() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makePack("rex", in: "a")
        try makePack("rex", in: "b")
        let found = PetPack.find(in: [root.appendingPathComponent("a"), root.appendingPathComponent("b")])
        #expect(found.count == 1)
        #expect(found.first?.folder.path.contains("/a/") == true)
    }

    @Test func petsSavedBeforePacksStillLoad() throws {
        var pet = PetCatalog.templates[0].makePet()
        pet.packID = nil
        let decoded = try JSONDecoder().decode(Pet.self, from: JSONEncoder().encode(pet))
        #expect(decoded.packID == nil)
    }
}
