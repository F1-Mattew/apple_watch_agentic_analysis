import CoreMotion
import Core

/// Accelerometer and device motion.
/// Uses batched sensors (800 / 200 Hz) when available, else the classic API (max 100 Hz).
final class MotionSource {
    private let batched = CMBatchedSensorManager()
    private let classic = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    private var accelDecimator = Decimator(factor: 1)
    private var motionDecimator = Decimator(factor: 1)

    /// `uptimeAtStart`: device uptime when the session started. Sensor timestamps use uptime.
    func start(rates: SensorRates, uptimeAtStart: TimeInterval, store: SessionStore) {
        if let hz = rates.accelerometerHz {
            startAccelerometer(hz: hz, t0: uptimeAtStart, store: store)
        }
        startDeviceMotion(hz: rates.deviceMotionHz, t0: uptimeAtStart, store: store)
    }

    func stop() {
        batched.stopAccelerometerUpdates()
        batched.stopDeviceMotionUpdates()
        classic.stopAccelerometerUpdates()
        classic.stopDeviceMotionUpdates()
    }

    private func startAccelerometer(hz: Int, t0: TimeInterval, store: SessionStore) {
        if CMBatchedSensorManager.isAccelerometerSupported {
            accelDecimator = Decimator(from: DeviceCapabilities.batchedAccelHz, to: hz)
            batched.startAccelerometerUpdates { [weak self] batch, _ in
                guard let self, let batch else { return }
                let samples = batch.compactMap { data -> Sample? in
                    self.accelDecimator.keep() ? Self.sample(data, t0: t0) : nil
                }
                store.append(.accelerometer, samples)
            }
        } else {
            classic.accelerometerUpdateInterval = 1 / Double(min(hz, DeviceCapabilities.classicHz))
            classic.startAccelerometerUpdates(to: queue) { data, _ in
                guard let data else { return }
                store.append(.accelerometer, [Self.sample(data, t0: t0)])
            }
        }
    }

    private func startDeviceMotion(hz: Int, t0: TimeInterval, store: SessionStore) {
        // Above 100 Hz we need batched sensors. Below, the classic API is cheaper.
        if hz > DeviceCapabilities.classicHz && CMBatchedSensorManager.isDeviceMotionSupported {
            motionDecimator = Decimator(from: DeviceCapabilities.batchedMotionHz, to: hz)
            batched.startDeviceMotionUpdates { [weak self] batch, _ in
                guard let self, let batch else { return }
                let samples = batch.compactMap { motion -> Sample? in
                    self.motionDecimator.keep() ? Self.sample(motion, t0: t0) : nil
                }
                store.append(.deviceMotion, samples)
            }
        } else {
            classic.deviceMotionUpdateInterval = 1 / Double(min(hz, DeviceCapabilities.classicHz))
            classic.startDeviceMotionUpdates(to: queue) { motion, _ in
                guard let motion else { return }
                store.append(.deviceMotion, [Self.sample(motion, t0: t0)])
            }
        }
    }

    private static func sample(_ data: CMAccelerometerData, t0: TimeInterval) -> Sample {
        let a = data.acceleration
        return Sample(time: data.timestamp - t0, values: [a.x, a.y, a.z])
    }

    private static func sample(_ m: CMDeviceMotion, t0: TimeInterval) -> Sample {
        let q = m.attitude.quaternion
        let r = m.rotationRate
        let g = m.gravity
        let u = m.userAcceleration
        return Sample(time: m.timestamp - t0, values: [
            q.x, q.y, q.z, q.w,
            r.x, r.y, r.z,
            g.x, g.y, g.z,
            u.x, u.y, u.z,
        ])
    }
}
