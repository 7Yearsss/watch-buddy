import CoreMotion
import Observation
import WatchKit

/// A quick, strong flick of the wrist: two hard jolts close together bump `shakes` (at most one every couple of
/// seconds) with a tap on the wrist. Reads motion only while someone looks (start/stop).
@MainActor @Observable
final class WristShake {
    private(set) var shakes = 0
    @ObservationIgnored private let motion = CMMotionManager()
    /// When the last hard jolt came, and when the last shake counted (device-motion timestamps, seconds).
    @ObservationIgnored private var lastJolt: TimeInterval = -.infinity
    @ObservationIgnored private var lastShake: TimeInterval = -.infinity

    /// User acceleration (gravity removed), in g, that counts as a jolt.
    private static let threshold = 2.2
    /// A second jolt must follow the first within this long.
    private static let window: TimeInterval = 0.4
    /// One dizzy spell at a time.
    private static let cooldown: TimeInterval = 2

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 40
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let a = m.userAcceleration
            guard (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot() > Self.threshold else { return }
            let t = m.timestamp
            let paired = t - self.lastJolt <= Self.window
            self.lastJolt = t
            guard paired, t - self.lastShake >= Self.cooldown else { return }
            self.lastShake = t
            self.lastJolt = -.infinity
            self.shakes += 1
            WKInterfaceDevice.current().play(.click)
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        lastJolt = -.infinity
    }
}
