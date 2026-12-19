import Testing
@testable import Core

@Test func modesMatchSpec() {
    #expect(CaptureMode.economy.accelerometerHz == nil)
    #expect(CaptureMode.balanced.accelerometerHz == 200)
    #expect(CaptureMode.maximum.accelerometerHz == 800)
    #expect(CaptureMode.maximum.deviceMotionHz == 200)
    #expect(!CaptureMode.economy.usesBarometer)
}

@Test func ratesAreCappedByDevice() {
    // Older watch: no batched sensors, 100 Hz max.
    let oldWatch = DeviceCapabilities(
        model: "Watch", osVersion: "26.0",
        accelMaxHz: 100, deviceMotionMaxHz: 100,
        hasGPS: true, hasBarometer: true
    )
    let rates = oldWatch.rates(for: .maximum)
    #expect(rates.accelerometerHz == 100)
    #expect(rates.deviceMotionHz == 100)
    #expect(oldWatch.rates(for: .economy).accelerometerHz == nil)
}

@Test func series8KeepsFullRates() {
    let series8 = DeviceCapabilities(
        model: "Watch", osVersion: "26.0",
        accelMaxHz: DeviceCapabilities.batchedAccelHz,
        deviceMotionMaxHz: DeviceCapabilities.batchedMotionHz,
        hasGPS: true, hasBarometer: true
    )
    #expect(series8.rates(for: .maximum) == SensorRates(accelerometerHz: 800, deviceMotionHz: 200))
}
