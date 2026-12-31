import AppKit
import FurryyCore
import SwiftUI

/// A borderless panel that can still take typing, like Spotlight.
private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
}

/// System blur behind the chat, so it reads as a native popover.
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Shows one small chat window beside whichever pet was double-clicked.
@MainActor
final class ChatPanelController: NSObject, NSWindowDelegate {
    private static let size = NSSize(width: 330, height: 430)
    private let model: AppModel
    private var panel: NSPanel?

    init(model: AppModel) {
        self.model = model
    }

    func open(for petID: UUID, beside petFrame: NSRect?) {
        guard model.pet(petID) != nil else { return }
        close()
        let panel = KeyPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: ChatView(model: model, petID: petID, onClose: { [weak self] in self?.close() }))
        panel.setFrameOrigin(origin(beside: petFrame))
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    func close() {
        panel?.delegate = nil
        panel?.close()
        panel = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    private func origin(beside petFrame: NSRect?) -> NSPoint {
        let screen = NSScreen.screens.first { screen in petFrame.map { screen.frame.intersects($0) } ?? false } ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        guard let petFrame else {
            return NSPoint(x: area.midX - Self.size.width / 2, y: area.midY - Self.size.height / 2)
        }
        var x = petFrame.minX - Self.size.width + 20
        if x < area.minX + 8 { x = petFrame.maxX - 20 }
        x = min(max(x, area.minX + 8), area.maxX - Self.size.width - 8)
        let y = min(max(petFrame.minY + 20, area.minY + 8), area.maxY - Self.size.height - 8)
        return NSPoint(x: x, y: y)
    }
}

struct ChatView: View {
    @ObservedObject var model: AppModel
    let petID: UUID
    var onClose: () -> Void

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let pet = model.pet(petID)
        VStack(spacing: 0) {
            header(pet)
            Divider()
            messageList(pet)
            if let notice = model.chatNotice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            inputBar(pet)
        }
        .frame(width: 330, height: 430)
        .background(VisualEffectBackground())
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .tint(Theme.accent)
        .onAppear { focused = true }
    }

    private func header(_ pet: Pet?) -> some View {
        HStack(spacing: 10) {
            if let pet {
                PetAvatar(pet: pet, photo: model.photo(for: pet), size: 40)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(pet?.name ?? "Pet")
                    .font(.system(.headline, design: .rounded))
                Text(model.usingClaude ? "Thinking with Claude" : "Built-in brain, works offline")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Close")
            .accessibilityLabel("Close chat")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func messageList(_ pet: Pet?) -> some View {
        let messages = model.messages(for: petID)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if messages.isEmpty {
                        Text("Say hello to \(pet?.name ?? "your pet"). Tell it things about you and it will remember them.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 60)
                            .padding(.horizontal, 24)
                    }
                    ForEach(messages) { message in
                        MessageRow(message: message)
                            .id(message.id)
                    }
                    if model.thinking.contains(petID) {
                        HStack {
                            ProgressView().controlSize(.small)
                            Spacer()
                        }
                        .padding(.leading, 6)
                        .id("thinking")
                    }
                }
                .padding(14)
            }
            .onChange(of: messages.count) { scrollToEnd(proxy, messages) }
            .onChange(of: model.thinking) { scrollToEnd(proxy, messages) }
            .onAppear { scrollToEnd(proxy, messages, animated: false) }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy, _ messages: [ChatMessage], animated: Bool = true) {
        guard let last = messages.last else { return }
        if animated {
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
        } else {
            proxy.scrollTo(last.id, anchor: .bottom)
        }
    }

    private func inputBar(_ pet: Pet?) -> some View {
        HStack(spacing: 8) {
            TextField("Message \(pet?.name ?? "")", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .focused($focused)
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(canSend ? Theme.accent : Color.secondary.opacity(0.5))
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(12)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.thinking.contains(petID)
    }

    private func send() {
        guard canSend else { return }
        let text = draft
        draft = ""
        Task { await model.send(text, to: petID) }
    }
}

private struct MessageRow: View {
    let message: ChatMessage

    var body: some View {
        let mine = message.role == .user
        HStack {
            if mine { Spacer(minLength: 40) }
            Text(message.text)
                .font(.system(.body, design: .rounded))
                .textSelection(.enabled)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .foregroundStyle(mine ? Color.white : Color.primary)
                .background(
                    mine ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.quaternary),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if !mine { Spacer(minLength: 40) }
        }
    }
}

/// A small still portrait of a pet on a soft backdrop.
struct PetAvatar: View {
    let pet: Pet
    var photo: NSImage?
    var size: CGFloat = 44
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PetFigure(pet: pet, pose: PetPose.make(activity: .idle, time: 1.3, since: 0, seed: 0), photo: photo)
            .frame(width: size * 1.25, height: size * 1.25)
            .offset(y: size * 0.16)
            .frame(width: size, height: size)
            .background(Theme.backdrop(scheme))
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
