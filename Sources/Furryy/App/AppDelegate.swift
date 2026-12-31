import AppKit
import FurryyCore
import SwiftUI

/// Wires the pieces together: the menu bar item, the pet windows and the main window.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = AppModel()
    private lazy var petWindows = PetWindowManager(model: model)
    private lazy var home = HomeWindowController(model: model)
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = makeMainMenu()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Furryy")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        petWindows.menuProvider = { [weak self] id in self?.petMenu(for: id) ?? NSMenu() }
        petWindows.start()
        model.start()

        if model.data.pets.isEmpty {
            home.show(section: .adopt)
        }
        if let index = CommandLine.arguments.firstIndex(of: "--demo-shots"), CommandLine.arguments.count > index + 1 {
            ClipPlayerNSView.playsWhenHidden = true
            runDemoShots(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        }
    }

    /// Developer tool: walks through the app and saves a picture of each screen, then quits.
    /// Use it with FURRYY_DATA_DIR pointing at an empty scratch folder.
    private func runDemoShots(to folder: URL) {
        Task {
            func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
            model.data.settings.hideInFullScreen = false // whatever else is open must not hide the pet
            await pause(1)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            Snapshot.captureWindows(to: folder, prefix: "arrival")
            for activity in PetActivity.allCases {
                model.pinnedActivity = activity
                await pause(1.4)
                Snapshot.captureWindows(to: folder, prefix: "mood-\(activity.rawValue)")
            }
            model.pinnedActivity = nil
            if let pet = model.data.pets.first { await tryTricks(on: pet.id, folder: folder) }
            if model.data.pets.isEmpty {
                for id in ["mochi", "biscuit"] {
                    if let template = PetCatalog.template(id: id) { model.adopt(template) }
                }
            }
            model.data.reminders = [
                Reminder(kind: .water, schedule: .once(Date())),
                Reminder(kind: .walk, schedule: .daily(minuteOfDay: 18 * 60)),
            ]
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let size = CGSize(width: 760, height: 620)
            func file(_ name: String) -> URL { folder.appendingPathComponent("\(name).png") }
            Snapshot.capture(PetsPage(model: model).tint(Theme.accent), size: size, to: file("page-pets"))
            Snapshot.capture(AdoptPage(model: model).tint(Theme.accent), size: CGSize(width: 760, height: 900), to: file("page-adopt"))
            Snapshot.capture(RemindersPage(model: model).tint(Theme.accent), size: size, to: file("page-reminders"))
            Snapshot.capture(SettingsPage(model: model).tint(Theme.accent), size: size, to: file("page-settings"))
            await pause(0.5)
            Snapshot.captureWindows(to: folder, prefix: "desktop")
            NSApp.terminate(nil)
        }
    }

    /// Presses the real buttons with made-up mouse events and prints what the pet does.
    private func tryTricks(on id: UUID, folder: URL) async {
        func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        func state() -> String { model.activities[id]?.rawValue ?? "-" }
        func click(_ x: CGFloat, _ y: CGFloat) async {
            guard let window = petWindows.panel(of: id) else { return }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                    window.sendEvent(event)
                }
                await pause(0.05)
            }
        }
        guard let pet = model.pet(id), let window = petWindows.panel(of: id) else { return }
        let side = PetWindowController.petSide(for: pet)
        let middle = window.frame.width / 2
        while model.activities[id] != .idle { await pause(0.3) }

        model.showControls(id, true)
        await pause(0.6)
        Snapshot.captureWindows(to: folder, prefix: "buttons")
        await click(middle, side + 50) // middle of the middle row: Chase Tail
        print("pressed the button in the middle:", state(), "- buttons still up:", model.showingControls.contains(id))
        await pause(1.5)
        await click(middle, side / 2)
        print("clicked the pet during a trick:", state())
        await pause(5)
        for _ in 0..<3 {
            await click(middle, side / 2)
            print("clicked the pet:", state())
            while model.activities[id] != .idle { await pause(0.3) }
        }
        model.perform(.fetching, by: id)
        for step in 0..<40 {
            print("twig", step, Int(petWindows.frame(of: id)?.midX ?? 0), state())
            if state() == "fetching", step % 3 == 0 { Snapshot.captureWindows(to: folder, prefix: "fetch-\(step)") }
            if state() == "presenting" { Snapshot.captureWindows(to: folder, prefix: "present-\(step)") }
            if state() == "idle" { break }
            await pause(0.4)
        }
        model.perform(.running, by: id)
        for step in 0..<16 {
            print("run", step, Int(petWindows.frame(of: id)?.midX ?? 0), model.facingRight.contains(id) ? "right" : "left", state())
            if step == 3 || step == 9 { Snapshot.captureWindows(to: folder, prefix: "run-\(step)") }
            await pause(0.5)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.flush()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        home.show()
        return true
    }

    // MARK: Menus

    /// The menu bar menu is rebuilt each time it opens so it always matches the pets.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(ActionMenuItem("Open Furryy", symbol: "macwindow") { [weak self] in self?.home.show() })
        menu.addItem(.separator())

        let visible = model.data.settings.petsVisible
        menu.addItem(ActionMenuItem(visible ? "Hide Pets" : "Show Pets", symbol: visible ? "eye.slash" : "eye") { [weak self] in
            self?.model.data.settings.petsVisible.toggle()
        })
        let quiet = model.isQuietForNow
        menu.addItem(ActionMenuItem(quiet ? "End Quiet Time" : "Quiet for an Hour", symbol: quiet ? "bell" : "bell.slash") { [weak self] in
            self?.model.setQuietForAnHour(!quiet)
        })

        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Adopt a Pet…", symbol: "heart") { [weak self] in self?.home.show(section: .adopt) })
        menu.addItem(ActionMenuItem("Settings…", symbol: "gearshape", key: ",") { [weak self] in self?.home.show(section: .settings) })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Quit Furryy", key: "q") { NSApp.terminate(nil) })
    }

    private func petMenu(for petID: UUID) -> NSMenu {
        let menu = NSMenu()
        guard let pet = model.pet(petID) else { return menu }
        let tricks = NSMenu()
        for trick in model.tricks(for: pet) {
            tricks.addItem(ActionMenuItem(trick.trickName) { [weak self] in self?.model.perform(trick, by: petID) })
        }
        let trickItem = NSMenuItem(title: "Tricks", action: nil, keyEquivalent: "")
        trickItem.image = NSImage(systemSymbolName: "tennisball", accessibilityDescription: nil)
        trickItem.submenu = tricks
        menu.addItem(trickItem)
        menu.addItem(ActionMenuItem(model.isNapping(petID) ? "Wake Up" : "Take a Nap", symbol: "moon.zzz") { [weak self] in
            self?.model.toggleNap(petID)
        })
        let sizes = NSMenu()
        for (title, scale) in [("Small", 0.75), ("Medium", 1.0), ("Large", 1.3)] {
            let item = ActionMenuItem(title) { [weak self] in self?.model.update(petID) { $0.scale = scale } }
            item.state = abs(pet.scale - scale) < 0.01 ? .on : .off
            sizes.addItem(item)
        }
        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        sizeItem.image = NSImage(systemSymbolName: "arrow.up.left.and.arrow.down.right", accessibilityDescription: nil)
        sizeItem.submenu = sizes
        menu.addItem(sizeItem)
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Hide Pets", symbol: "eye.slash") { [weak self] in self?.model.data.settings.petsVisible = false })
        menu.addItem(ActionMenuItem("Open Furryy", symbol: "macwindow") { [weak self] in self?.home.show() })
        // The menu bar paw can be hidden behind a notch, so quitting must be possible from here too.
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Quit Furryy") { NSApp.terminate(nil) })
        return menu
    }

    /// The standard menus, so copy, paste and window shortcuts work in text fields.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: "About Furryy", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(ActionMenuItem("Settings…", key: ",") { [weak self] in self?.home.show(section: .settings) })
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Furryy", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Furryy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")

        for menu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.windowsMenu = window
        return main
    }
}
