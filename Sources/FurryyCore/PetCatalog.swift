import Foundation

/// A ready-made pet anyone can adopt with one click.
public struct PetTemplate: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let species: Species
    public let coat: Coat
    public let personality: Personality
    public let tagline: String

    public func makePet(named customName: String? = nil) -> Pet {
        let trimmed = customName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Pet(name: trimmed.isEmpty ? name : trimmed, species: species, coat: coat, personality: personality)
    }
}

public enum PetCatalog {
    public static let templates: [PetTemplate] = [
        PetTemplate(
            id: "mochi", name: "Mochi", species: .cat,
            coat: Coat(base: "FBF3E4", belly: "FFFFFF", accent: "E9D8BD"),
            personality: .gentle, tagline: "A cream cat who likes warm keyboards"),
        PetTemplate(
            id: "miso", name: "Miso", species: .cat,
            coat: Coat(base: "F2A65A", belly: "FFE9CF", accent: "D9823B", striped: true),
            personality: .playful, tagline: "An orange tabby with one brain cell, used well"),
        PetTemplate(
            id: "sumi", name: "Sumi", species: .cat,
            coat: Coat(base: "5E5A63", belly: "8C8792", accent: "45414A"),
            personality: .sassy, tagline: "A charcoal cat who judges your tabs"),
        PetTemplate(
            id: "biscuit", name: "Biscuit", species: .dog,
            coat: Coat(base: "E8B274", belly: "FFF4E3", accent: "C98B4B"),
            personality: .playful, tagline: "A shiba who thinks every email is a walk"),
        PetTemplate(
            id: "tofu", name: "Tofu", species: .dog,
            coat: Coat(base: "FFFDF8", belly: "FFFFFF", accent: "EADFCF"),
            personality: .gentle, tagline: "A small white cloud of a dog"),
        PetTemplate(
            id: "kuri", name: "Kuri", species: .dog,
            coat: Coat(base: "9B6B4A", belly: "E9CBA7", accent: "6F4A32"),
            personality: .sleepy, tagline: "A chestnut pup, professionally drowsy"),
        PetTemplate(
            id: "dango", name: "Dango", species: .rabbit,
            coat: Coat(base: "FFFFFF", belly: "FFF6F7", accent: "F3E6E8"),
            personality: .gentle, tagline: "A snow rabbit with very good manners"),
        PetTemplate(
            id: "yuzu", name: "Yuzu", species: .rabbit,
            coat: Coat(base: "F7E3A1", belly: "FFF8DD", accent: "E6C96B"),
            personality: .playful, tagline: "A lemon-coloured rabbit, all zoomies"),
        PetTemplate(
            id: "pico", name: "Pico", species: .bird,
            coat: Coat(base: "A9D3EE", belly: "F3FAFF", accent: "6FAFD8"),
            personality: .playful, tagline: "A sky-blue bird with opinions"),
        PetTemplate(
            id: "kiwi", name: "Kiwi", species: .bird,
            coat: Coat(base: "B5D98A", belly: "F4FBE6", accent: "86B85A"),
            personality: .sassy, tagline: "A green bird who repeats nothing, on principle"),
        PetTemplate(
            id: "maple", name: "Maple", species: .fox,
            coat: Coat(base: "EE8B4E", belly: "FFF7EC", accent: "5A3B2E"),
            personality: .sassy, tagline: "A fox who knows where the snacks are"),
        PetTemplate(
            id: "nori", name: "Nori", species: .bear,
            coat: Coat(base: "A77B58", belly: "EBD2B4", accent: "7C573C"),
            personality: .sleepy, tagline: "A small bear in a permanent autumn"),
    ]

    public static func template(id: String) -> PetTemplate? {
        templates.first { $0.id == id }
    }

    /// Neutral coat for pets made from a photo (only used for accents).
    public static let photoCoat = Coat(base: "FBF3E4", belly: "FFFFFF", accent: "E9D8BD")
}
