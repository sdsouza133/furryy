import AVFoundation
import FurryyCore
import SwiftUI

/// Plays a pack's see-through video loops, fading softly from one activity to the next.
struct ClipPlayerView: NSViewRepresentable {
    let pack: PetPack
    let activity: PetActivity
    var still = false
    var mirrored = false

    func makeNSView(context: Context) -> ClipPlayerNSView {
        let view = ClipPlayerNSView()
        view.show(pack.clipURL(for: activity), still: still, mirrored: mirrored)
        return view
    }

    func updateNSView(_ view: ClipPlayerNSView, context: Context) {
        view.show(pack.clipURL(for: activity), still: still, mirrored: mirrored)
    }

    static func dismantleNSView(_ view: ClipPlayerNSView, coordinator: ()) {
        view.stop()
    }
}

final class ClipPlayerNSView: NSView {
    /// One looping clip and the layer that shows it.
    private final class Clip {
        let player = AVQueuePlayer()
        let layer: AVPlayerLayer
        private let looper: AVPlayerLooper
        var readiness: NSKeyValueObservation?

        init(url: URL) {
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            player.isMuted = true
            // A pet on the desktop must never keep the screen awake.
            player.preventsDisplaySleepDuringVideoPlayback = false
            layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspect
            layer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            layer.opacity = 0
        }
    }

    /// Developer snapshots run with the screen locked too, where no window counts as visible.
    static var playsWhenHidden = false

    private static let fade: CFTimeInterval = 0.22

    private var clips: [URL: Clip] = [:]
    private var current: URL?
    private var still = false
    /// How fast the clip on show plays. A run uses it to match the legs to the ground covered.
    var pace: Float = 1 { didSet { if pace != oldValue { updatePlayback() } } }
    /// Keeps playing while the pet is out of sight past the edge of the screen.
    var playsOffscreen = false { didSet { if playsOffscreen != oldValue { updatePlayback() } } }
    private var occlusion: NSObjectProtocol?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clips.values.forEach(place)
        CATransaction.commit()
    }

    /// Rests the video while nobody can see the window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        occlusion.map(NotificationCenter.default.removeObserver)
        occlusion = nil
        guard let window else { return }
        occlusion = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePlayback() }
        }
        updatePlayback()
    }

    /// Fits a clip to the view without touching its left-right flip.
    private func place(_ clip: Clip) {
        clip.layer.bounds = CGRect(origin: .zero, size: bounds.size)
        clip.layer.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    func show(_ url: URL, still: Bool, mirrored: Bool = false) {
        self.still = still
        defer {
            // Only the clip on show turns round, at once, with no in-between.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            clips[url]?.layer.setAffineTransform(CGAffineTransform(scaleX: mirrored ? -1 : 1, y: 1))
            CATransaction.commit()
        }
        guard url != current else { return updatePlayback() }
        let previous = current
        current = url

        let clip = clips[url] ?? makeClip(url)
        clip.player.seek(to: .zero)
        updatePlayback()

        // Swap only once the new clip has a picture, so the pet never blinks out.
        if clip.layer.isReadyForDisplay {
            crossfade(from: previous, to: url)
        } else {
            clip.readiness = clip.layer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] layer, _ in
                guard layer.isReadyForDisplay else { return }
                DispatchQueue.main.async { self?.crossfade(from: previous, to: url) }
            }
        }
    }

    var isMirrored: Bool {
        current.flatMap { clips[$0] }.map { $0.layer.affineTransform().a < 0 } ?? false
    }

    /// The frame this clip has reached, for the developer snapshots. Decoded from the file,
    /// because the layer gives no picture while the screen is locked.
    func currentFrame() -> CGImage? {
        guard let current, let clip = clips[current], clip.layer.isReadyForDisplay,
              let asset = clip.player.currentItem?.asset else { return nil }
        return try? AVAssetImageGenerator(asset: asset).copyCGImage(at: clip.player.currentTime(), actualTime: nil)
    }

    func stop() {
        occlusion.map(NotificationCenter.default.removeObserver)
        occlusion = nil
        clips.values.forEach { $0.player.pause() }
        clips.removeAll()
    }

    private func makeClip(_ url: URL) -> Clip {
        let clip = Clip(url: url)
        place(clip)
        layer?.addSublayer(clip.layer)
        clips[url] = clip
        return clip
    }

    private func crossfade(from previous: URL?, to url: URL) {
        guard let clip = clips[url] else { return }
        clip.readiness = nil
        guard url == current else { return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(previous == nil ? 0 : Self.fade)
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated { self?.updatePlayback() }
        }
        for (key, other) in clips { other.layer.opacity = key == url ? 1 : 0 }
        CATransaction.commit()
    }

    private func updatePlayback() {
        let visible = Self.playsWhenHidden || playsOffscreen || (window?.occlusionState.contains(.visible) ?? false)
        for (url, clip) in clips {
            let fadingOut = clip.layer.presentation().map { $0.opacity > 0.01 } ?? false
            if visible, !still, url == current || fadingOut {
                clip.player.rate = url == current ? pace : 1
            } else {
                clip.player.pause()
            }
        }
    }
}
