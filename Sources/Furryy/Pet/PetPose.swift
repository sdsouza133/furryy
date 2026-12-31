import Foundation
import FurryyCore

/// Everything the painter needs to draw one frame.
struct PetPose {
    enum Eyes { case open, closed, happy, wide }
    enum Mouth { case smile, open, flat }

    var breath = 0.0          // -1...1
    var eyes = Eyes.open
    var mouth = Mouth.smile
    var headDrop = 0.0        // points the head sinks
    var headTilt = 0.0        // radians
    var squash = 1.0          // vertical scale of the whole pet
    var lift = 0.0            // points the whole pet rises (negative is up)
    var tilt = 0.0            // radians, whole pet
    var tail = 0.0            // radians
    var armLeft = 0.0         // points down
    var armRight = 0.0
    var wave: Double?         // radians, right arm raised and waving
    var armsTucked = false
    var lookX = 0.0
    var lookY = 0.0
    var blush = 0.55
    var laptop = false
    var sweat = false
    var zzz: Double?          // seconds since the nap began
    var hearts: Double?       // seconds since the petting began

    /// - Parameters:
    ///   - time: a steadily running clock, in seconds
    ///   - since: seconds since the activity began
    ///   - seed: per-pet offset so two pets never move in step
    ///   - motion: 1 for full movement, lower when Reduce Motion is on
    static func make(activity: PetActivity, time: Double, since: Double, seed: Double, motion: Double = 1) -> PetPose {
        var pose = PetPose()
        let t = time + seed * 10

        pose.breath = sin(t * 2 * .pi / 3.4)
        let cycle = t.truncatingRemainder(dividingBy: 4.6)
        let doubleBlink = Int(t / 4.6) % 3 == 0 && cycle > 0.3 && cycle < 0.42
        if cycle < 0.13 || doubleBlink { pose.eyes = .closed }
        pose.tail = sin(t * 2.0) * 0.16 * motion
        pose.lookX = sin(t * 0.37) * 2.2
        pose.lookY = cos(t * 0.23) * 0.8
        pose.headTilt = sin(t * 0.5) * 0.025 * motion

        switch activity {
        case .idle:
            break
        case .typing:
            pose.laptop = true
            let tap = sin(since * 16)
            pose.armLeft = max(0, tap) * 5
            pose.armRight = max(0, -tap) * 5
            pose.lookX = 0
            pose.lookY = 3
            pose.headDrop = 2 + sin(since * 8) * 0.8 * motion
            pose.headTilt = 0
        case .napping:
            pose.eyes = .closed
            pose.mouth = .flat
            pose.breath = 0
            pose.headDrop = 12
            pose.headTilt = 0.07
            pose.squash = 0.93 + 0.025 * sin(t * 2 * .pi / 5)
            pose.tail = 0
            pose.armsTucked = true
            pose.zzz = since
        case .petted:
            pose.eyes = .happy
            pose.mouth = .open
            pose.blush = 1
            pose.squash = 0.93 + 0.05 * abs(sin(since * 7)) * motion
            pose.tail = sin(since * 14) * 0.32
            pose.hearts = since
        case .greeting:
            pose.eyes = .happy
            pose.mouth = .open
            pose.lift = -abs(sin(since * 7)) * 12 * motion
            pose.wave = sin(since * 12) * 0.45
            pose.blush = 0.8
        case .held:
            pose.eyes = .wide
            pose.mouth = .flat
            pose.squash = 1.05
            pose.tilt = sin(since * 5) * 0.07 * motion
            pose.lift = -6
            pose.sweat = true
            pose.lookX = 0
            pose.lookY = 2
        case .running, .rolling, .playing, .spinning, .bowing, .fetching, .presenting:
            // Drawn pets hop along happily.
            pose.eyes = .happy
            pose.mouth = .open
            pose.lift = -abs(sin(since * 9)) * 14 * motion
            pose.squash = 1 + 0.05 * sin(since * 18) * motion
            pose.tilt = sin(since * 9) * 0.06 * motion
            pose.tail = sin(since * 14) * 0.3
        }
        return pose
    }
}
