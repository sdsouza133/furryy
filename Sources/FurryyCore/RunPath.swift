import Foundation

/// A dash to the far side of the screen and back home. Works out where the pet is at any moment.
public struct RunPath: Equatable, Sendable {
    public let home: Double
    public let far: Double
    public let speed: Double

    /// Runs towards whichever side has more room. Nil when there is hardly any room at all.
    public init?(home: Double, left: Double, right: Double, speed: Double) {
        let far = home - left > right - home ? left : right
        guard abs(far - home) >= 80, speed > 0 else { return nil }
        self.home = home
        self.far = far
        self.speed = speed
    }

    public var duration: TimeInterval { 2 * abs(far - home) / speed }

    public func position(at elapsed: TimeInterval) -> (x: Double, facingRight: Bool) {
        let half = duration / 2
        let outward = elapsed < half
        let progress = min(max(outward ? elapsed / half : 2 - elapsed / half, 0), 1)
        return (home + (far - home) * progress, (far > home) == outward)
    }
}
