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

/// Sits over the pet and handles the mouse: drag to move, click or stroke to pet,
/// throw to make it run, double-click for a trick, right-click for the menu.
final class PetInteractionView: NSView {
    var onStroke: () -> Void = {}
    var onTrick: () -> Void = {}
    var onPress: () -> Void = {}
    var onThrow: () -> Void = {}
    var onPickUp: () -> Void = {}
    var onPutDown: () -> Void = {}
    var menuProvider: () -> NSMenu? = { nil }

    private var mouseDownAt: NSPoint?
    private var windowOriginAtMouseDown: NSPoint = .zero
    private var dragging = false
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
        onPress()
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
        } else if event.clickCount >= 2 {
            onTrick()
        } else {
            onStroke()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = menuProvider() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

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
                        .padding(.bottom, -side * 0.06)
                        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                        .id(bubble.id)
                }
                LivePetView(pet: pet, activity: model.activities[petID] ?? .idle, photo: model.photo(for: pet), pack: model.pack(for: pet), mirrored: model.facingRight.contains(petID))
                    .frame(width: side, height: side)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(response: 0.35, dampingFraction: 0.72), value: model.bubbles[petID])
        }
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
    static let bubbleRoom: CGFloat = 130
    static let minWidth: CGFloat = 256

    static func petSide(for pet: Pet) -> CGFloat {
        200 * CGFloat(min(max(pet.scale, Pet.scaleRange.lowerBound), Pet.scaleRange.upperBound))
    }

    let petID: UUID
    let panel: NSPanel
    private let interaction = PetInteractionView()
    private unowned let model: AppModel
    private var run: (path: RunPath, start: CFTimeInterval, y: CGFloat)?
    private var runTimer: Timer?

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
        interaction.onTrick = { [weak model] in model?.performRandomTrick(id) }
        interaction.onThrow = { [weak model] in model?.perform(.running, by: id) }
        interaction.onPress = { [weak self] in self?.stopRun(interrupted: true) }
        interaction.onPickUp = { [weak model] in model?.hold(id) }
        interaction.onPutDown = { [weak self, weak model] in
            guard let frame = self?.panel.frame else { return }
            model?.release(id, at: CGPoint(x: frame.midX, y: frame.minY))
        }
        interaction.menuProvider = { menu(id) }
        layout(for: pet, index: 0)
    }

    // MARK: Running

    /// Dashes to the far side of the screen and back to where it was. Returns the seconds it takes.
    func startRun() -> TimeInterval? {
        guard run == nil, let screen = panel.screen ?? NSScreen.main else { return nil }
        let half = interaction.frame.width / 2
        let path = RunPath(
            home: panel.frame.midX,
            left: screen.visibleFrame.minX + half,
            right: screen.visibleFrame.maxX - half,
            speed: 440 * interaction.frame.width / 200)
        guard let path else { return nil }
        run = (path, CACurrentMediaTime(), panel.frame.minY)
        model.turn(petID, right: path.position(at: 0).facingRight)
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
        if model.facingRight.contains(petID) != now.facingRight { model.turn(petID, right: now.facingRight) }
        if elapsed >= run.path.duration { stopRun(interrupted: false) }
    }

    private func stopRun(interrupted: Bool) {
        guard run != nil else { return }
        runTimer?.invalidate()
        runTimer = nil
        run = nil
        model.runEnded(petID, stoppedAt: interrupted ? CGPoint(x: panel.frame.midX, y: panel.frame.minY) : nil)
    }

    func close() {
        runTimer?.invalidate()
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
        model.startRun = { [weak self] id in self?.controllers[id]?.startRun() }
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
