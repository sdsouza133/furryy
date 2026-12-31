import Foundation

/// A pet made of short see-through video loops, one per activity. A pack is a folder:
///
///     bruno/
///       pack.json     name, species, personality…
///       poster.png    a still, used for portraits
///       idle.mov      one loop per activity (HEVC with alpha)
///       napping.mov …
///
/// Only `idle.mov` is required. Any missing activity falls back to it.
public struct PetPack: Identifiable, Equatable, Sendable {
    public struct Manifest: Codable, Equatable, Sendable {
        public var name: String
        public var species: Species
        public var personality: Personality
        public var tagline: String
        /// The first thing the pet says when it arrives. Optional.
        public var hello: String?

        public init(name: String, species: Species, personality: Personality, tagline: String, hello: String? = nil) {
            self.name = name
            self.species = species
            self.personality = personality
            self.tagline = tagline
            self.hello = hello
        }
    }

    /// The folder's name.
    public let id: String
    public let folder: URL
    public let manifest: Manifest

    public var posterURL: URL { folder.appendingPathComponent("poster.png") }

    /// Reads a pack folder. Returns nil if it is not a usable pack.
    public init?(folder: URL) {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("pack.json")),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              FileManager.default.fileExists(atPath: Self.clip(.idle, in: folder).path)
        else { return nil }
        id = folder.lastPathComponent
        self.folder = folder
        self.manifest = manifest
    }

    public func clipURL(for activity: PetActivity) -> URL {
        let url = Self.clip(activity, in: folder)
        return FileManager.default.fileExists(atPath: url.path) ? url : Self.clip(.idle, in: folder)
    }

    /// The tricks this pack has clips for.
    public var tricks: [PetActivity] {
        PetActivity.tricks.filter { trick in
            // Bringing something back takes three clips: running out, running home, putting it down.
            let needed: [PetActivity] = trick == .fetching ? [.running, .fetching, .presenting] : [trick]
            return needed.allSatisfy { FileManager.default.fileExists(atPath: Self.clip($0, in: folder).path) }
        }
    }

    public func makePet() -> Pet {
        var pet = Pet(
            name: manifest.name, species: manifest.species,
            coat: PetCatalog.photoCoat, personality: manifest.personality)
        pet.packID = id
        pet.scale = 1.25
        return pet
    }

    /// Every usable pack in the given folders. The first folder wins if two share a name.
    public static func find(in directories: [URL]) -> [PetPack] {
        var seen: Set<String> = []
        return directories.flatMap { directory -> [PetPack] in
            let folders = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            return folders
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .compactMap(PetPack.init(folder:))
        }
        .filter { seen.insert($0.id).inserted }
    }

    private static func clip(_ activity: PetActivity, in folder: URL) -> URL {
        folder.appendingPathComponent("\(activity.rawValue).mov")
    }
}
