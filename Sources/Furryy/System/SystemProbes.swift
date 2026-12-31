import AppKit
import FurryyCore
import ServiceManagement

/// Asks macOS how long ago the last key press and the last input of any kind were.
///
/// This is the whole of what Furryy knows about typing. It never sees which keys were
/// pressed, and it needs no Accessibility or Input Monitoring permission.
enum InputProbe {
    static func snapshot() -> InputSnapshot {
        let state = CGEventSourceStateID.combinedSessionState
        let key = CGEventSource.secondsSinceLastEventType(state, eventType: .keyDown)
        let others: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged]
        let pointer = others.map { CGEventSource.secondsSinceLastEventType(state, eventType: $0) }.min() ?? key
        return InputSnapshot(secondsSinceKey: key, secondsSinceInput: min(key, pointer))
    }
}

/// Tells whether the app in front is using a whole screen (a film, a game, a talk).
enum FullScreenProbe {
    static func frontmostAppIsFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }

        let screenSizes = NSScreen.screens.map(\.frame.size)
        for window in windows {
            guard (window[kCGWindowOwnerPID as String] as? Int32) == front.processIdentifier,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let boundsDict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict)
            else { continue }
            if screenSizes.contains(where: { abs($0.width - bounds.width) < 1 && abs($0.height - bounds.height) < 1 }) {
                return true
            }
        }
        return false
    }
}

/// Opens Furryy when the Mac starts. Only works from the bundled .app.
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
