import SwiftUI
import FurryyCore

/// Developer tools, run from the command line. They draw the pets to image files so
/// the artwork can be checked (and the app icon built) without opening the app.
@MainActor
enum Snapshot {
    /// `Furryy --snapshot <folder>` writes a contact sheet of every pet in every mood.
    static func writeContactSheet(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let activities = PetActivity.allCases
        let sheet = VStack(spacing: 8) {
            ForEach(PetCatalog.templates) { template in
                HStack(spacing: 8) {
                    ForEach(activities, id: \.self) { activity in
                        PetFigure(
                            pet: template.makePet(),
                            pose: PetPose.make(activity: activity, time: 1.3, since: 0.7, seed: 0))
                            .frame(width: 160, height: 160)
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.paper)
        try write(sheet, scale: 1, to: folder.appendingPathComponent("pets.png"))
    }

    /// `Furryy --render-icon <file.png>` writes the 1024 px app icon.
    /// Give it a second picture to put that pet on the icon instead.
    static func writeIcon(to file: URL, poster: NSImage? = nil, face: CGPoint = CGPoint(x: 0.5, y: 0.33)) throws {
        guard let mochi = PetCatalog.template(id: "mochi") else { return }
        let icon = ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Theme.sky, Theme.paper, Theme.meadow], startPoint: .top, endPoint: .bottom))
            if let poster {
                // Close in on the face.
                Image(nsImage: poster).resizable().interpolation(.high)
                    .frame(width: 1300, height: 1300)
                    .offset(x: (0.5 - face.x) * 1300, y: (0.5 - face.y) * 1300 + 20)
            } else {
                PetFigure(pet: mochi.makePet(), pose: PetPose.make(activity: .idle, time: 1.3, since: 0, seed: 0))
                    .frame(width: 760, height: 760)
                    .offset(y: 30)
            }
        }
        .frame(width: 824, height: 824)
        .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
        .padding(100)
        try write(icon, scale: 1, to: file)
    }

    static func write(_ view: some View, scale: CGFloat, to file: URL) throws {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
        renderer.scale = scale
        guard let image = renderer.cgImage else {
            throw CocoaError(.fileWriteUnknown)
        }
        let rep = NSBitmapImageRep(cgImage: image)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: file)
    }

    /// Saves a picture of every visible window's contents into the folder.
    static func captureWindows(to folder: URL, prefix: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (index, window) in NSApp.windows.filter(\.isVisible).enumerated() {
            guard let view = window.contentView, view.bounds.width > 1,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            drawClips(in: view, onto: rep)
            guard let png = rep.representation(using: .png, properties: [:]) else { continue }
            try? png.write(to: folder.appendingPathComponent("\(prefix)-\(index).png"))
        }
    }

    /// Video is not part of a view's own picture, so add the frame each clip is showing.
    private static func drawClips(in root: NSView, onto rep: NSBitmapImageRep) {
        func clips(_ view: NSView) -> [ClipPlayerNSView] {
            (view as? ClipPlayerNSView).map { [$0] } ?? view.subviews.flatMap(clips)
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for clip in clips(root) {
            guard let image = clip.currentFrame() else { continue }
            var frame = clip.convert(clip.bounds, to: root)
            if root.isFlipped { frame.origin.y = root.bounds.height - frame.maxY }
            guard let context = NSGraphicsContext.current?.cgContext else { continue }
            context.saveGState()
            if clip.isMirrored {
                context.translateBy(x: frame.midX * 2, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            context.draw(image, in: frame)
            context.restoreGState()
        }
    }

    /// Saves a picture of one SwiftUI view, laid out at the given size in an off-screen window.
    /// (The main window's split view cannot be captured directly.)
    static func capture(_ view: some View, size: CGSize, to file: URL) {
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).background(.background))
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            drawClips(in: host, onto: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
        }
        window.close()
    }
}
