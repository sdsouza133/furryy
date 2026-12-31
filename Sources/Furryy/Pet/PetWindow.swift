import AppKit
import Combine
import FurryyCore
import SwiftUI

/// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, symbol: String? = nil, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("Not used") }

    @objc private func run() { handler() }
}

/// Lets buttons inside a pet's bubble respond to the first click, even though the
/// pet window never becomes the active window.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Sits over the pet and handles the mouse: click for a trick, stroke to pet, drag to move,
/// throw to make it run, right-click for the menu. Pointing at the pet shows its trick buttons.
final class PetInteractionView: NSView {
    var onStroke: () -> Void = {}
    var onTrick: () -> Void = {}
    var onHover: () -> Void = {}
    /// Called as the button goes down. True when it caught the pet in the middle of a run.
    var onPress: () -> Bool = { false }
    var onThrow: () -> Void = {}
    var onPickUp: () -> Void = {}
    var onPutDown: () -> Void = {}
    var menuProvider: () -> NSMenu? = { nil }

    private var mouseDownAt: NSPoint?
    private var windowOriginAtMouseDown: NSPoint = .zero
    private var dragging = false
    private var caught = false
    /// Where the pointer was during the last moments of a drag, to tell a throw from a careful put-down.
    private var trail: [(point: NSPoint, time: TimeInterval)] = []
    private static let throwSpeed: CGFloat = 1300 // points per second
    private var lastMove: (point: NSPoint, time: TimeInterval)?
    private var strokeDistance: CGFloat = 0
    private var strokeCooldownUntil: TimeInterval = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self))
    }

    override func mouseDown(with event: NSEvent) {
        caught = onPress()
        trail = []
        mouseDownAt = NSEvent.mouseLocation
        windowOriginAtMouseDown = window?.frame.origin ?? .zero
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownAt, let window else { return }
        let now = NSEvent.mouseLocation
        let delta = NSPoint(x: now.x - start.x, y: now.y - start.y)
        if !dragging, hypot(delta.x, delta.y) > 4 {
            dragging = true
            onPickUp()
        }
        trail = trail.filter { event.timestamp - $0.time < 0.12 } + [(now, event.timestamp)]
        if dragging {
            window.setFrameOrigin(NSPoint(x: windowOriginAtMouseDown.x + delta.x, y: windowOriginAtMouseDown.y + delta.y))
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseDownAt = nil; dragging = false }
        if dragging {
            onPutDown()
            if let first = trail.first, event.timestamp - first.time < 0.2 {
                let end = NSEvent.mouseLocation
                let time = max(0.02, event.timestamp - first.time)
                if hypot(end.x - first.point.x, end.y - first.point.y) / time > Self.throwSpeed { onThrow() }
            }
        } else if caught {
            onStroke()
        } else {
            onTrick()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = menuProvider() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func mouseEntered(with event: NSEvent) { onHover() }

    /// Moving the pointer back and forth over the pet counts as stroking it.
    override func mouseMoved(with event: NSEvent) {
        let point = NSEvent.mouseLocation
        let time = event.timestamp
        if let last = lastMove, time - last.time < 0.4 {
            strokeDistance += hypot(point.x - last.point.x, point.y - last.point.y)
        } else {
            strokeDistance = 0
        }
        lastMove = (point, time)
        if strokeDistance > 320, time > strokeCooldownUntil {
            strokeDistance = 0
            strokeCooldownUntil = time + 4
            onStroke()
        }
    }

    override func mouseExited(with event: NSEvent) {
        lastMove = nil
        strokeDistance = 0
    }
}

/// What is drawn inside a pet's window: the pet, with its speech bubble above.
struct PetStageView: View {
    @ObservedObject var model: AppModel
    let petID: UUID

    var body: some View {
        if let pet = model.pet(petID) {
            let side = PetWindowController.petSide(for: pet)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if let bubble = model.bubbles[petID] {
                    BubbleView(
                        bubble: bubble,
                        onDone: { bubble.reminderID.map(model.completeReminder) },
                        onLater: { bubble.reminderID.map { model.snoozeReminder($0) } })
                        .padding(.bottom, model.showingControls.contains(petID) ? 0 : -side * 0.06)
                        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                        .id(bubble.id)
                }
                if model.showingControls.contains(petID) {
                    TrickButtons(model: model, pet: pet)
                        .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
                }
                LivePetView(pet: pet, activity: model.activities[petID] ?? .idle, photo: model.photo(for: pet), pack: model.pack(for: pet), mirrored: model.facingRight.contains(petID))
                    .frame(width: side, height: side)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(response: 0.35, dampingFraction: 0.72), value: model.bubbles[petID])
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: model.showingControls.contains(petID))
        }
    }
}

/// Small labelled buttons above a pet, so nobody has to know about right-clicking.
struct TrickButtons: View {
    @ObservedObject var model: AppModel
    let pet: Pet

    private var choices: [(title: String, action: () -> Void)] {
        let tricks = model.tricks(for: pet).map { trick in
            (title: trick.trickName, action: { model.perform(trick, by: pet.id) })
        }
        return tricks + [(title: model.isNapping(pet.id) ? "Wake Up" : "Nap", action: { model.toggleNap(pet.id) })]
    }

    var body: some View {
        let all = choices
        VStack(spacing: 5) {
            ForEach(Array(stride(from: 0, to: all.count, by: 3)), id: \.self) { start in
                HStack(spacing: 5) {
                    ForEach(start..<min(start + 3, all.count), id: \.self) { index in
                        Button(all[index].title) {
                            model.showControls(pet.id, false)
                            all[index].action()
                        }
                        .buttonStyle(ChipStyle())
                    }
                }
            }
        }
        .padding(7)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 7, y: 3)
        .padding(.bottom, 2)
    }
}

private struct ChipStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(configuration.isPressed || hovering ? Color.white : Color.primary)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                configuration.isPressed || hovering ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.quaternary),
                in: Capsule())
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

struct BubbleView: View {
    let bubble: Bubble
    var onDone: () -> Void = {}
    var onLater: () -> Void = {}

    var body: some View {
        VStack(spacing: -1) {
            VStack(alignment: .leading, spacing: 8) {
                Text(bubble.text)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if bubble.reminderID != nil {
                    HStack(spacing: 6) {
                        Button("Done", action: onDone)
                            .buttonStyle(.borderedProminent)
                        Button("In 10 min", action: onLater)
                            .buttonStyle(.bordered)
                    }
                    .controlSize(.small)
                    .tint(Theme.accent)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            BubbleTail()
                .fill(Color(nsColor: .windowBackgroundColor))
                .frame(width: 16, height: 8)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.2), radius: 7, y: 3)
        .frame(maxWidth: 232)
        .padding(.horizontal, 10)
        .padding(.top, 10)
    }
}

private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 2))
        return path
    }
}

/// One floating, see-through window per pet. It never takes keyboard focus.
@MainActor
final class PetWindowController {
    /// Space above the pet for its bubble and its trick buttons.
    static let bubbleRoom: CGFloat = 215
    /// How far above the pet the pointer may wander before the buttons go away.
    private static let controlsHeight: CGFloat = 106
    static let minWidth: CGFloat = 276

    static func petSide(for pet: Pet) -> CGFloat {
        200 * CGFloat(min(max(pet.scale, Pet.scaleRange.lowerBound), Pet.scaleRange.upperBound))
    }

    let petID: UUID
    let panel: NSPanel
    private let interaction = PetInteractionView()
    private unowned let model: AppModel
    private var run: (path: RunPath, start: CFTimeInterval, y: CGFloat)?
    private var runTimer: Timer?
    private var hoverTimer: Timer?
    private var pointerLeftAt: Date?

    init(pet: Pet, model: AppModel, menu: @escaping (UUID) -> NSMenu) {
        petID = pet.id
        self.model = model
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("\(pet.name), desktop pet")

        let container = NSView()
        let hosting = FirstClickHostingView(rootView: PetStageView(model: model, petID: pet.id))
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        container.addSubview(interaction)
        panel.contentView = container

        let id = pet.id
        interaction.onStroke = { [weak model] in model?.stroke(id) }
        interaction.onTrick = { [weak model] in model?.click(id) }
        interaction.onHover = { [weak self] in self?.pointerArrived() }
        interaction.onThrow = { [weak model] in model?.perform(.running, by: id) }
        interaction.onPress = { [weak self] in
            guard let self, self.run != nil else { return false }
            self.stopRun(interrupted: true)
            return true
        }
        interaction.onPickUp = { [weak self, weak model] in
            self?.hideControls()
            model?.hold(id)
        }
        interaction.onPutDown = { [weak self, weak model] in
            guard let frame = self?.panel.frame else { return }
            model?.release(id, at: CGPoint(x: frame.midX, y: frame.minY))
        }
        interaction.menuProvider = { menu(id) }
        layout(for: pet, index: 0)
    }

    // MARK: Trick buttons

    /// Shows the buttons while the pointer is on the pet or on the buttons, then puts them away.
    /// It watches the pointer itself because this window is never the active one.
    private func pointerArrived() {
        guard hoverTimer == nil, run == nil else { return }
        pointerLeftAt = nil
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    private func followPointer() {
        let pet = interaction.frame.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
        let zone = NSRect(x: panel.frame.minX, y: pet.minY, width: panel.frame.width, height: pet.height + Self.controlsHeight)
        let showing = model.showingControls.contains(petID)
        let activity = model.activities[petID] ?? .idle
        if (showing ? zone : pet).contains(NSEvent.mouseLocation), run == nil, activity != .held {
            pointerLeftAt = nil
            if !showing, !activity.isTrick, NSEvent.pressedMouseButtons == 0 { model.showControls(petID, true) }
        } else if let left = pointerLeftAt {
            if Date().timeIntervalSince(left) > 0.5 { hideControls() }
        } else {
            pointerLeftAt = Date()
        }
    }

    private func hideControls() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        pointerLeftAt = nil
        model.showControls(petID, false)
    }

    // MARK: Running

    /// Points per second for a 200-point pet: the speed the paws push back in a running clip.
    private static let runSpeed: CGFloat = 440

    /// Dashes to the far side of the screen and back to where it was. Returns the seconds it takes.
    /// To fetch something it goes out of sight past the nearer edge first.
    func startRun(offscreen: Bool) -> TimeInterval? {
        guard run == nil, let screen = panel.screen ?? NSScreen.main else { return nil }
        let half = interaction.frame.width / 2
        let home = panel.frame.midX
        let speed = Self.runSpeed * interaction.frame.width / 200
        let path: RunPath?
        if offscreen {
            let out = panel.frame.width / 2 + 60
            let left = screen.frame.minX - out, right = screen.frame.maxX + out
            // The far edge when it sits right beside the near one, so there is something to see.
            let near = home - left < right - home ? left : right
            let far = near == left ? right : left
            path = RunPath(home: home, far: abs(near - home) < screen.frame.width * 0.3 ? far : near, speed: speed)
        } else {
            path = RunPath(
                home: home, left: screen.visibleFrame.minX + half, right: screen.visibleFrame.maxX - half,
                speed: speed, laps: Int.random(in: 0..<3) == 0 ? 2 : 1)
        }
        guard let path else { return nil }
        hideControls()
        run = (path, CACurrentMediaTime(), panel.frame.minY)
        model.turn(petID, right: path.position(at: 0).facingRight)
        clipView()?.playsOffscreen = true
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepRun() }
        }
        RunLoop.main.add(timer, forMode: .common)
        runTimer = timer
        return path.duration
    }

    private func stepRun() {
        guard let run else { return }
        let elapsed = CACurrentMediaTime() - run.start
        let now = run.path.position(at: elapsed)
        panel.setFrameOrigin(NSPoint(x: now.x - panel.frame.width / 2, y: run.y))
        if model.facingRight.contains(petID) != now.facingRight { model.turn(petID, right: now.facingRight, homeward: now.homeward) }
        // The legs go exactly as fast as the ground, or the paws would seem to slide.
        clipView()?.pace = Float(max(0.35, now.pace))
        if elapsed >= run.path.duration { stopRun(interrupted: false) }
    }

    private func stopRun(interrupted: Bool) {
        guard run != nil else { return }
        runTimer?.invalidate()
        runTimer = nil
        run = nil
        clipView()?.pace = 1
        clipView()?.playsOffscreen = false
        model.runEnded(petID, stoppedAt: interrupted ? CGPoint(x: panel.frame.midX, y: panel.frame.minY) : nil)
    }

    private func clipView() -> ClipPlayerNSView? {
        func find(_ view: NSView) -> ClipPlayerNSView? {
            (view as? ClipPlayerNSView) ?? view.subviews.lazy.compactMap(find).first
        }
        return panel.contentView.flatMap(find)
    }

    func close() {
        runTimer?.invalidate()
        hoverTimer?.invalidate()
        run = nil
        panel.close()
    }

    /// Sizes and places the window so the pet's feet sit on its saved spot.
    func layout(for pet: Pet, index: Int) {
        guard run == nil else { return }
        let side = Self.petSide(for: pet)
        let width = max(side, Self.minWidth)
        let height = side + Self.bubbleRoom
        let anchor = savedAnchor(for: pet) ?? Self.defaultAnchor(index: index)
        let frame = NSRect(x: anchor.x - width / 2, y: anchor.y, width: width, height: height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        interaction.frame = NSRect(x: (width - side) / 2, y: 0, width: side, height: side)
    }

    private func savedAnchor(for pet: Pet) -> CGPoint? {
        guard let x = pet.anchorX, let y = pet.anchorY else { return nil }
        let point = CGPoint(x: x, y: y)
        // If the screen it was on is gone, start again from the default spot.
        return NSScreen.screens.contains { $0.frame.insetBy(dx: -40, dy: -40).contains(point) } ? point : nil
    }

    static func defaultAnchor(index: Int) -> CGPoint {
        let area = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return CGPoint(x: area.maxX - 150 - CGFloat(index) * 190, y: area.minY + 6)
    }
}

/// Keeps one window per pet, in step with the saved data.
@MainActor
final class PetWindowManager {
    private let model: AppModel
    private var controllers: [UUID: PetWindowController] = [:]
    private var subscriptions: Set<AnyCancellable> = []
    var menuProvider: (UUID) -> NSMenu = { _ in NSMenu() }

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        model.startRun = { [weak self] id, offscreen in self?.controllers[id]?.startRun(offscreen: offscreen) }
        model.$data
            .map(\.pets)
            .removeDuplicates()
            .sink { [weak self] pets in self?.sync(pets) }
            .store(in: &subscriptions)
        model.$data
            .map(\.settings.petsVisible)
            .combineLatest(model.$hiddenForFullScreen)
            .map { $0 && !$1 }
            .removeDuplicates()
            .sink { [weak self] visible in self?.setVisible(visible) }
            .store(in: &subscriptions)
    }

    func panel(of petID: UUID) -> NSPanel? {
        controllers[petID]?.panel
    }

    func frame(of petID: UUID) -> NSRect? {
        controllers[petID]?.panel.frame
    }

    private func sync(_ pets: [Pet]) {
        let ids = Set(pets.map(\.id))
        for (id, controller) in controllers where !ids.contains(id) {
            controller.close()
            controllers[id] = nil
        }
        for (index, pet) in pets.enumerated() {
            if let controller = controllers[pet.id] {
                controller.layout(for: pet, index: index)
            } else {
                let controller = PetWindowController(
                    pet: pet, model: model,
                    menu: { [weak self] id in self?.menuProvider(id) ?? NSMenu() })
                controller.layout(for: pet, index: index)
                controllers[pet.id] = controller
                if model.data.settings.petsVisible, !model.hiddenForFullScreen {
                    controller.panel.orderFrontRegardless()
                }
            }
        }
    }

    private func setVisible(_ visible: Bool) {
        for controller in controllers.values {
            if visible {
                controller.panel.orderFrontRegardless()
            } else {
                controller.panel.orderOut(nil)
            }
        }
    }
}
