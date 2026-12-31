import SwiftUI
import FurryyCore

/// One still frame of a pet. Pure: the same inputs always draw the same picture.
struct PetFigure: View {
    let pet: Pet
    let pose: PetPose
    var photo: NSImage?

    var body: some View {
        if let photo {
            photoBody(photo)
        } else {
            Canvas { context, size in
                PetPainter.draw(&context, size: size, species: pet.species, coat: pet.coat, pose: pose)
            }
        }
    }

    /// A cut-out photo, moved as one piece: it breathes, bounces, tips over to nap.
    private func photoBody(_ image: NSImage) -> some View {
        GeometryReader { proxy in
            let unit = proxy.size.height / PetPainter.design
            let stretch = pose.squash * (1 + 0.012 * pose.breath)
            ZStack {
                Canvas { context, size in
                    PetPainter.drawBackdrop(&context, size: size, pose: pose)
                }
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.top, 34 * unit)
                    .padding(.bottom, 12 * unit)
                    .padding(.horizontal, 18 * unit)
                    .scaleEffect(x: 1 / stretch.squareRoot(), y: stretch, anchor: .bottom)
                    .rotationEffect(.radians(pose.tilt + pose.headTilt + (pose.zzz == nil ? 0 : -0.1)), anchor: .bottom)
                    .offset(y: (pose.lift + pose.headDrop * 0.4) * unit)
                Canvas { context, size in
                    PetPainter.drawOverlay(&context, size: size, pose: pose)
                }
            }
        }
    }
}

/// An animated pet that plays the right motion for what it is doing.
struct LivePetView: View {
    let pet: Pet
    let activity: PetActivity
    var photo: NSImage?
    var pack: PetPack?
    /// Turned to face right. Clips and drawings face left by default.
    var mirrored = false

    @State private var activityStart = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let pose = PetPose.make(
                activity: activity,
                time: timeline.date.timeIntervalSinceReferenceDate,
                since: max(0, timeline.date.timeIntervalSince(activityStart)),
                seed: pet.motionSeed,
                motion: reduceMotion ? 0.2 : 1)
            if let pack {
                ZStack {
                    if activity != .held {
                        Canvas { context, size in
                            PetPainter.drawBackdrop(&context, size: size, pose: PetPose())
                        }
                    }
                    ClipPlayerView(pack: pack, activity: activity, still: reduceMotion, mirrored: mirrored)
                    Canvas { context, size in
                        var effects = pose
                        effects.laptop = false // the clip has its own
                        PetPainter.drawOverlay(&context, size: size, pose: effects)
                    }
                }
            } else {
                PetFigure(pet: pet, pose: pose, photo: photo)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: activity) { activityStart = Date() }
        .accessibilityElement()
        .accessibilityLabel("\(pet.name) the \(pet.species.rawValue), \(activity.displayName)")
    }
}

extension Pet {
    /// A stable number between 0 and 1 so each pet blinks and sways on its own beat.
    var motionSeed: Double {
        Double(id.uuid.0) / 255
    }
}
