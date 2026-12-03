import CoreMotion
import Observation

/// Which way the phone leans (−1 … 1, left to right), smoothed; read only while someone looks (start/stop).
@MainActor @Observable
final class Tilt {
    private(set) var lean: Double = 0
    @ObservationIgnored private let motion = CMMotionManager()

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            // Ignore a phone lying flat: no "down" to lean towards.
            let x = abs(g.z) > 0.9 ? 0 : max(-1, min(1, g.x))
            self.lean += (x - self.lean) * 0.15
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        lean = 0
    }
}
