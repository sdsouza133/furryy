import AppKit
import FurryyCore
import SwiftUI

/// The main window: where pets are adopted and everything is set up.
@MainActor
final class HomeWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private let openChat: (UUID) -> Void
    private var window: NSWindow?

    init(model: AppModel, openChat: @escaping (UUID) -> Void) {
        self.model = model
        self.openChat = openChat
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
            window.contentViewController = NSHostingController(rootView: HomeView(model: model, openChat: openChat))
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
    var openChat: (UUID) -> Void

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
                case .pets: PetsPage(model: model, openChat: openChat)
                case .adopt: AdoptPage(model: model)
                case .reminders: RemindersPage(model: model)
                case .memories: MemoriesPage(model: model)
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
    var openChat: (UUID) -> Void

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
                    subtitle: "They live on your desktop. Drag one to move it, click or stroke it to pet it, double-click to chat.")
                Toggle("Show pets on the desktop", isOn: $model.data.settings.petsVisible)
                    .toggleStyle(.switch)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 400), spacing: 16)], spacing: 16) {
                    ForEach(model.data.pets) { pet in
                        PetCard(model: model, pet: pet, openChat: openChat)
                    }
                }
            }
        }
    }
}

private struct PetCard: View {
    @ObservedObject var model: AppModel
    let pet: Pet
    var openChat: (UUID) -> Void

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
                    openChat(pet.id)
                } label: {
                    Label("Chat", systemImage: "bubble.left.fill")
                }
                .buttonStyle(.borderedProminent)

                Button(model.isNapping(pet.id) ? "Wake" : "Nap") { model.toggleNap(pet.id) }

                Spacer()

                Menu {
                    Button("Clear Chat History") { model.clearChat(pet.id) }
                    Divider()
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
            Text("\(pet.name) and your chat history with them will be removed. This can't be undone.")
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<Pet, Value>) -> Binding<Value> {
        Binding(
            get: { (model.pet(pet.id) ?? pet)[keyPath: keyPath] },
            set: { value in model.update(pet.id) { $0[keyPath: keyPath] = value } })
    }
}
