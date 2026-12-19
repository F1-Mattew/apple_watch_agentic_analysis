import CoreMotion
import Core
#if os(watchOS)
import WatchKit
#else
import UIKit
#endif

/// Reads what this device can capture.
enum CapabilityDetector {
    @MainActor
    static func detect() -> DeviceCapabilities {
        // Batched sensors give 800 Hz accel / 200 Hz motion on Series 8 and newer.
        let batched = CMBatchedSensorManager.isAccelerometerSupported
            && CMBatchedSensorManager.isDeviceMotionSupported

        #if os(watchOS)
        let device = WKInterfaceDevice.current()
        let model = device.model
        let osVersion = device.systemVersion
        #else
        let device = UIDevice.current
        let model = device.model
        let osVersion = device.systemVersion
        #endif

        return DeviceCapabilities(
            model: model,
            osVersion: osVersion,
            accelMaxHz: batched ? DeviceCapabilities.batchedAccelHz : DeviceCapabilities.classicHz,
            deviceMotionMaxHz: batched ? DeviceCapabilities.batchedMotionHz : DeviceCapabilities.classicHz,
            hasGPS: true, // no API for this; every supported device has GPS
            hasBarometer: CMAltimeter.isRelativeAltitudeAvailable()
        )
    }
}
