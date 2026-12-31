import Foundation

/// A dash to the far side of the screen and back home, once or more. Works out where the pet
/// is at any moment. It speeds up, slows down to turn round, and slows down to stop.
public struct RunPath: Equatable, Sendable {
    public struct Moment: Equatable, Sendable {
        public var x: Double
        public var facingRight: Bool
        /// Speed right now, from 0 (standing) to 1 (flat out).
        public var pace: Double
        /// True on the way back to where it started.
        public var homeward = false
    }

    public let home: Double
    public let far: Double
    public let speed: Double
    public let laps: Int
    /// Seconds to reach full speed, and to stop again.
    public let ramp: TimeInterval

    /// Runs towards whichever side has more room. Nil when there is hardly any room at all.
    public init?(home: Double, left: Double, right: Double, speed: Double, laps: Int = 1, ramp: TimeInterval = 0.45) {
        let far = home - left > right - home ? left : right
        self.init(home: home, far: far, speed: speed, laps: laps, ramp: ramp)
    }

    /// Runs to one exact spot and back.
    public init?(home: Double, far: Double, speed: Double, laps: Int = 1, ramp: TimeInterval = 0.45) {
        guard abs(far - home) >= 80, speed > 0, laps > 0, ramp > 0 else { return nil }
        self.home = home
        self.far = far
        self.speed = speed
        self.laps = laps
        self.ramp = ramp
    }

    private var distance: Double { abs(far - home) }
    /// A short dash never reaches full speed.
    private var topSpeed: Double { min(speed, (distance * speed / ramp).squareRoot()) }
    private var rampTime: TimeInterval { ramp * topSpeed / speed }
    private var legDuration: TimeInterval { distance / topSpeed + rampTime }

    public var duration: TimeInterval { legDuration * Double(2 * laps) }

    public func position(at elapsed: TimeInterval) -> Moment {
        let time = min(max(elapsed, 0), duration)
        let leg = min(Int(time / legDuration), 2 * laps - 1)
        let outward = leg % 2 == 0
        let (travelled, pace) = progress(at: time - Double(leg) * legDuration)
        let from = outward ? home : far
        let to = outward ? far : home
        return Moment(x: from + (to - from) * travelled, facingRight: to > from, pace: pace, homeward: !outward)
    }

    /// Share of one leg covered after this many seconds, and the pace then.
    private func progress(at time: TimeInterval) -> (Double, Double) {
        let slowing = legDuration - rampTime
        if time < rampTime {
            return (topSpeed * time * time / (2 * rampTime) / distance, time / rampTime * topSpeed / speed)
        }
        if time > slowing {
            let left = max(0, legDuration - time)
            return (1 - topSpeed * left * left / (2 * rampTime) / distance, left / rampTime * topSpeed / speed)
        }
        return (topSpeed * (time - rampTime / 2) / distance, topSpeed / speed)
    }
}
