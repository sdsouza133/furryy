import AppKit
import FurryyCore
import SwiftUI
import UniformTypeIdentifiers

struct AdoptPage: View {
    @ObservedObject var model: AppModel
    @State private var filter: Species?

    var body: some View {
        PageScroll {
            PageHeader(
                title: "Adopt",
                subtitle: "Bring home a friend. Every pet is free, and you can keep as many as your desk can hold.")

            if !packs.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 280), spacing: 16)], spacing: 16) {
                    ForEach(packs) { pack in
                        AdoptCard(name: pack.manifest.name, tagline: pack.manifest.tagline, pet: pack.makePet(), pack: pack) {
                            model.adopt(pack)
                            model.homeSection = .pets
                        }
                    }
                }
            }

            PhotoAdoption(model: model)

            HStack {
                Text("Ready to come home")
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                Spacer()
                Picker("Kind", selection: $filter) {
                    Text("All").tag(Species?.none)
                    ForEach(Species.allCases, id: \.self) { Text($0.displayName).tag(Species?.some($0)) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 280), spacing: 16)], spacing: 16) {
                ForEach(PetCatalog.templates.filter { filter == nil || $0.species == filter }) { template in
                    AdoptCard(name: template.name, tagline: template.tagline, pet: template.makePet()) {
                        model.adopt(template)
                        model.homeSection = .pets
                    }
                }
            }
        }
    }

    /// Packs whose pet is not home yet.
    private var packs: [PetPack] {
        model.packs.filter { pack in !model.data.pets.contains { $0.packID == pack.id } }
    }
}

private struct AdoptCard: View {
    let name: String
    let tagline: String
    let pet: Pet
    var pack: PetPack?
    var adopt: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LivePetView(pet: preview, activity: .idle, pack: pack)
                .frame(height: 120)
                .frame(maxWidth: .infinity)
                .background(Theme.backdrop(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                Text(tagline)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            Button("Adopt \(name)", action: adopt)
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
        }
        .padding(12)
        .card()
    }

    // A fixed id keeps the preview's blinking steady between redraws.
    private var preview: Pet {
        Pet(id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
            name: name, species: pet.species, coat: pet.coat, personality: pet.personality)
    }
}

/// Turn a photo into a pet. The photo is processed on this Mac and never uploaded.
private struct PhotoAdoption: View {
    @ObservedObject var model: AppModel

    private enum Stage: Equatable {
        case empty
        case working
        case ready(png: Data)
        case failed(String)
    }

    @State private var stage = Stage.empty
    @State private var preview: NSImage?
    @State private var name = ""
    @State private var species = Species.cat
    @State private var personality = Personality.gentle
    @State private var dropTargeted = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            dropZone
                .frame(width: 210, height: 210)

            VStack(alignment: .leading, spacing: 10) {
                Text("From your own photo")
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                Text("Pick a clear photo of your cat, your dog, or anything you love. Furryy lifts it out of the background and brings it to life on your desktop. The photo never leaves your Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if case .ready(let png) = stage {
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                        GridRow {
                            Text("Name")
                            TextField("Their name", text: $name)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 220)
                        }
                        GridRow {
                            Text("Kind")
                            Picker("Kind", selection: $species) {
                                ForEach(Species.allCases, id: \.self) { Text($0.displayName).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                        GridRow {
                            Text("Personality")
                            Picker("Personality", selection: $personality) {
                                ForEach(Personality.allCases, id: \.self) { Text($0.displayName).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                    HStack {
                        Button("Bring Home") { bringHome(png) }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                        Button("Choose Another…", action: choosePhoto)
                    }
                } else {
                    Button("Choose Photo…", action: choosePhoto)
                        .buttonStyle(.borderedProminent)
                        .disabled(stage == .working)
                    if case .failed(let message) = stage {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .card()
    }

    private var dropZone: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.backdrop(scheme))
            switch stage {
            case .ready:
                if let preview {
                    LivePetView(pet: previewPet, activity: .idle, photo: preview)
                        .padding(8)
                }
            case .working:
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Finding your pet…").font(.callout).foregroundStyle(.secondary)
                }
            case .empty, .failed:
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 34))
                        .foregroundStyle(Theme.accent)
                    Text("Drop a photo here")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    dropTargeted ? Theme.accent : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: dropTargeted ? 2.5 : 1.5, dash: [6, 5])))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in process(url) }
            }
            return true
        }
        .accessibilityLabel("Photo drop area")
    }

    private var previewPet: Pet {
        Pet(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: name, species: species, coat: PetCatalog.photoCoat, personality: personality)
    }

    private func choosePhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a clear photo of your pet"
        if panel.runModal() == .OK, let url = panel.url {
            process(url)
        }
    }

    private func process(_ url: URL) {
        stage = .working
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try PhotoCutout.makeSticker(from: url) }
            }.value
            switch result {
            case .success(let sticker):
                preview = NSImage(data: sticker.png)
                if let detected = sticker.animal.flatMap(Species.init(rawValue:)) { species = detected }
                stage = .ready(png: sticker.png)
            case .failure(let error):
                stage = .failed(error.localizedDescription)
            }
        }
    }

    private func bringHome(_ png: Data) {
        do {
            try model.adoptPhoto(png: png, name: name, species: species, personality: personality)
            stage = .empty
            preview = nil
            name = ""
            model.homeSection = .pets
        } catch {
            stage = .failed("The photo could not be saved: \(error.localizedDescription)")
        }
    }
}
