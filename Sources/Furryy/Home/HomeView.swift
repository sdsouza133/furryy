import AppKit
import FurryyCore
import SwiftUI

/// The main window: where pets are adopted and everything is set up.
@MainActor
final class HomeWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show(section: HomeSection? = nil) {
        if let section { model.homeSection = section }
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 900, height: 620),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "Furryy"
            window.titlebarAppearsTransparent = true
            window.toolbarStyle = .unified
            window.minSize = NSSize(width: 780, height: 520)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentViewController = NSHostingController(rootView: HomeView(model: model))
            window.setContentSize(NSSize(width: 900, height: 620))
            window.center()
            window.setFrameAutosaveName("FurryyHome")
            self.window = window
        }
        // Show in the Dock while the main window is open; go back to menu-bar-only after.
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

struct HomeView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(HomeSection.allCases, selection: selection) { section in
                Label(section.title, systemImage: section.symbol)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 230)
        } detail: {
            Group {
                switch model.homeSection {
                case .pets: PetsPage(model: model)
                case .adopt: AdoptPage(model: model)
                case .reminders: RemindersPage(model: model)
                case .settings: SettingsPage(model: model)
                }
            }
            .navigationTitle(model.homeSection.title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .tint(Theme.accent)
    }

    private var selection: Binding<HomeSection?> {
        Binding(get: { model.homeSection }, set: { if let value = $0 { model.homeSection = value } })
    }
}

/// A page's scrolling body with a consistent width and margins.
struct PageScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: My Pets

struct PetsPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.data.pets.isEmpty {
            ContentUnavailableView {
                Label("No pets yet", systemImage: "pawprint")
            } description: {
                Text("Adopt a ready-made friend, or turn a photo of your own pet into one.")
            } actions: {
                Button("Adopt a Pet") { model.homeSection = .adopt }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            PageScroll {
                PageHeader(
                    title: "My Pets",
                    subtitle: "They live on your desktop. Click one for a surprise trick, or point at it to choose one. Drag to move it, stroke it to pet it, throw it for a run.")
                Toggle("Show pets on the desktop", isOn: $model.data.settings.petsVisible)
                    .toggleStyle(.switch)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 400), spacing: 16)], spacing: 16) {
                    ForEach(model.data.pets) { pet in
                        PetCard(model: model, pet: pet)
                    }
                }
            }
        }
    }
}

private struct PetCard: View {
    @ObservedObject var model: AppModel
    let pet: Pet

    @State private var confirmingGoodbye = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LivePetView(pet: pet, activity: model.activities[pet.id] ?? .idle, photo: model.photo(for: pet), pack: model.pack(for: pet))
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .background(Theme.backdrop(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: binding(\.name))
                    .textFieldStyle(.plain)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .accessibilityLabel("Pet name")
                Text("\(pet.photoFile == nil ? pet.species.displayName : "From your photo") · \((model.activities[pet.id] ?? .idle).displayName)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Picker("Personality", selection: binding(\.personality)) {
                ForEach(Personality.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .help(pet.personality.blurb)

            HStack {
                Image(systemName: "pawprint.fill").font(.caption).foregroundStyle(.secondary)
                Slider(value: binding(\.scale), in: Pet.scaleRange)
                    .accessibilityLabel("Size on the desktop")
                Image(systemName: "pawprint.fill").font(.title3).foregroundStyle(.secondary)
            }

            HStack {
                Button {
                    model.performRandomTrick(pet.id)
                } label: {
                    Label("Do a Trick", systemImage: "tennisball.fill")
                }
                .buttonStyle(.borderedProminent)

                Button(model.isNapping(pet.id) ? "Wake" : "Nap") { model.toggleNap(pet.id) }

                Spacer()

                Menu {
                    Button("Say Goodbye…", role: .destructive) { confirmingGoodbye = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("More actions for \(pet.name)")
            }
        }
        .padding(14)
        .card()
        .confirmationDialog("Say goodbye to \(pet.name)?", isPresented: $confirmingGoodbye) {
            Button("Say Goodbye", role: .destructive) { model.sendAway(pet.id) }
        } message: {
            Text(pet.photoFile == nil
                ? "\(pet.name) will leave your desktop. You can adopt again at any time."
                : "\(pet.name) will leave your desktop, and the cut-out photo will be removed from Furryy.")
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<Pet, Value>) -> Binding<Value> {
        Binding(
            get: { (model.pet(pet.id) ?? pet)[keyPath: keyPath] },
            set: { value in model.update(pet.id) { $0[keyPath: keyPath] = value } })
    }
}
