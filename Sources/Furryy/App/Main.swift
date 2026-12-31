import AppKit

@main
@MainActor
enum Main {
    static func main() throws {
        // Developer tools: draw the artwork to files instead of opening the app.
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--snapshot"), arguments.count > index + 1 {
            try Snapshot.writeContactSheet(to: URL(fileURLWithPath: arguments[index + 1]))
            return
        }
        if let index = arguments.firstIndex(of: "--render-icon"), arguments.count > index + 1 {
            try Snapshot.writeIcon(
                to: URL(fileURLWithPath: arguments[index + 1]),
                poster: arguments.count > index + 2 ? NSImage(contentsOfFile: arguments[index + 2]) : nil,
                face: arguments.count > index + 4
                    ? CGPoint(x: Double(arguments[index + 3]) ?? 0.5, y: Double(arguments[index + 4]) ?? 0.33)
                    : CGPoint(x: 0.5, y: 0.33))
            return
        }
        if let index = arguments.firstIndex(of: "--cutout"), arguments.count > index + 2 {
            let sticker = try PhotoCutout.makeSticker(from: URL(fileURLWithPath: arguments[index + 1]))
            try sticker.png.write(to: URL(fileURLWithPath: arguments[index + 2]))
            print("Recognised: \(sticker.animal ?? "no cat or dog")")
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
