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
    static func writeIcon(to file: URL) throws {
        guard let mochi = PetCatalog.template(id: "mochi") else { return }
        let icon = ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Theme.sky, Theme.paper, Theme.meadow], startPoint: .top, endPoint: .bottom))
            PetFigure(pet: mochi.makePet(), pose: PetPose.make(activity: .idle, time: 1.3, since: 0, seed: 0))
                .frame(width: 760, height: 760)
                .offset(y: 30)
        }
        .frame(width: 824, height: 824)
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
            guard let png = rep.representation(using: .png, properties: [:]) else { continue }
            try? png.write(to: folder.appendingPathComponent("\(prefix)-\(index).png"))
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
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
        }
        window.close()
    }
}
