import Foundation
import WatchKit
import Core

/// Starts and stops a session and wires every sensor to the store.
@MainActor
final class RecordingController: ObservableObject {
    enum State {
        case idle
        case starting
        case recording
        case finished(SessionManifest)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var live: SessionManifest?
    @Published private(set) var metrics = LiveMetrics()
    @Published private(set) var liveSettings = LiveSettings.defaults(for: .free)
    @Published private(set) var isPaused = false
    @Published var errorMessage: String?

    private let workout = WorkoutSession()
    private let motion = MotionSource()
    private let location = LocationSource()
    private let altitude = AltitudeSource()
    private var store: SessionStore?
    private var startDate = Date()
    private var timer: Timer?
    private var ticks = 0
    private var tracker: LiveTracker?
    /// Restarts motion with the same clock. Set while recording.
    private var startMotion: (() -> Void)?
    /// Session time when motion last started.
    private var motionStartedAt: TimeInterval = 0

    /// One instance, shared with Siri intents and the widget link.
    static let shared = RecordingController()

    private init() {
        // Nothing records yet: close sessions cut short by a crash or empty battery.
        SessionStore.finishInterrupted(root: Self.sessionsRoot)
        WatchTransfer.shared.activate()
    }

    /// Sessions live in Application Support/Sessions.
    nonisolated static var sessionsRoot: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Sessions")
    }

    func start(activity: ActivityKind, mode: CaptureMode, calibration: FieldCalibration? = nil) async {
        await start(type: .builtIn(activity), mode: mode, calibration: calibration)
    }

    func start(type: SessionType, mode: CaptureMode, calibration: FieldCalibration? = nil) async {
        guard case .idle = state else { return }
        state = .starting

        let capabilities = CapabilityDetector.detect()
        var plan = RecordingPlan(activity: type.base, mode: mode, capabilities: capabilities)
        // Custom types choose GPS themselves.
        plan.gps = type.gps && capabilities.hasGPS
        plan.compass = mode.usesCompass && type.gps
        let date = Date()

        do {
            var manifest = SessionManifest(plan: plan, capabilities: capabilities, startDate: date, batteryStart: Self.battery())
            manifest.calibration = calibration
            manifest.sessionType = type.isBuiltIn ? nil : type.ref
            let store = try SessionStore(root: Self.sessionsRoot, manifest: manifest)
            self.store = store
            startDate = date
            startTracker(settings: LiveSettingsStore.load(type), snow: type.base == .snow, store: store)

            // The workout must run before batched sensors can start.
            try await workout.start(activity: type.base, outdoor: type.gps, at: date)
            startSensors(plan: plan, store: store)
            startTimer()
            WKInterfaceDevice.current().play(.start)
            state = .recording
        } catch {
            errorMessage = error.localizedDescription
            store = nil
            state = .idle
        }
    }

    /// Saves the current moment. Returns the marker's index.
    @discardableResult
    func mark() -> Int? {
        guard let store else { return nil }
        store.mark(Marker(time: Date().timeIntervalSince(startDate)))
        live = store.snapshot
        tracker?.setMarks(live?.markers.count ?? 0)
        // Strong enough to feel while moving.
        WKInterfaceDevice.current().play(.success)
        return live.map { $0.markers.count - 1 }
    }

    /// Pauses only exist for snow, where lifts take half the day.
    var canPause: Bool { live?.plan.activity == .snow }

    func togglePause() {
        guard canPause else { return }
        if isPaused {
            tracker?.setPaused(false)
            resume(byUser: true)
        } else {
            tracker?.setPaused(true)
            pause(automatic: false)
        }
        if let tracker { metrics = tracker.metrics }
    }

    /// Motion and GPS rest. Barometer and heart rate go on: they are tiny,
    /// and the barometer tells when the next run starts.
    private func pause(automatic: Bool) {
        guard case .recording = state, !isPaused, let store else { return }
        isPaused = true
        motion.stop()
        location.setPaused(true)
        store.beginPause(at: Date().timeIntervalSince(startDate), automatic: automatic)
        WKInterfaceDevice.current().play(.stop)
    }

    private func resume(byUser: Bool) {
        guard case .recording = state, isPaused, let store else { return }
        isPaused = false
        store.endPause(at: Date().timeIntervalSince(startDate), byUser: byUser)
        location.setPaused(false)
        startMotion?()
        WKInterfaceDevice.current().play(.start)
    }

    func annotate(markerAt index: Int, label: String) {
        guard let store else { return }
        store.annotate(markerAt: index, label: label)
        live = store.snapshot
        WKInterfaceDevice.current().play(.success)
    }

    func stop() async {
        guard case .recording = state, let store else { return }
        timer?.invalidate()
        motion.stop()
        location.stop()
        altitude.stop()
        startMotion = nil

        let end = Date()
        if isPaused { store.endPause(at: end.timeIntervalSince(startDate), byUser: false) }
        isPaused = false
        if let tracker { metrics = tracker.finish() }
        logBattery()
        await workout.end(at: end)
        let final = store.finish(endDate: end, batteryEnd: Self.battery())
        WatchTransfer.shared.send(sessionDir: store.directory)
        self.store = nil
        tracker = nil
        WKInterfaceDevice.current().play(.stop)
        state = .finished(final)
    }

    /// Back to the start screen after the summary.
    func reset() {
        elapsed = 0
        metrics = LiveMetrics()
        live = nil
        state = .idle
    }

    // MARK: - Private

    private func startSensors(plan: RecordingPlan, store: SessionStore) {
        let start = startDate
        // Motion timestamps are device uptime. Find uptime at session start.
        let uptimeAtStart = ProcessInfo.processInfo.systemUptime - Date().timeIntervalSince(start)
        let clock = SessionClock(startDate: start, uptimeAtStart: uptimeAtStart)

        workout.onHeartRate = { date, bpm in
            store.append(.heartRate, [Sample(time: date.timeIntervalSince(start), values: [bpm])])
        }
        startMotion = { [weak self, motion] in
            motion.start(rates: plan.rates, uptimeAtStart: uptimeAtStart, store: store)
            self?.motionStartedAt = Date().timeIntervalSince(start)
        }
        startMotion?()
        if plan.barometer {
            altitude.start(clock: clock, store: store)
        }
        if plan.gps || plan.compass {
            location.onLocations = { [workout] in workout.addRoute($0) }
            location.start(gps: plan.gps, compass: plan.compass, clock: clock, store: store)
        }
        logBattery()
    }

    /// Live values: every written sample also goes to the tracker.
    private func startTracker(settings: LiveSettings, snow: Bool, store: SessionStore) {
        liveSettings = settings
        metrics = LiveMetrics()
        let haptics = settings.hapticOnEvent
        let tracker = LiveTracker(heartRateLimit: settings.heartRateLimit.map { Double($0) }, snow: snow) { event in
            Task { @MainActor in
                switch event {
                case .liftStarted: Self.shared.pause(automatic: true)
                case .descentStarted: Self.shared.resume(byUser: false)
                default: Self.buzz(event, haptics: haptics)
                }
            }
        }
        self.tracker = tracker
        store.onAppend = { kind, samples in tracker.feed(kind, samples) }
    }

    private static func buzz(_ event: LiveEvent, haptics: Bool) {
        switch event {
        case .heartRateHigh: WKInterfaceDevice.current().play(.notification)
        case .sprint where haptics: WKInterfaceDevice.current().play(.directionUp)
        case .jump where haptics: WKInterfaceDevice.current().play(.click)
        default: break
        }
    }

    private func startTimer() {
        ticks = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        elapsed = Date().timeIntervalSince(startDate)
        live = store?.snapshot
        if let tracker { metrics = tracker.metrics }
        ticks += 1
        // One battery reading per minute, to measure drain per mode.
        if ticks % 60 == 0 { logBattery() }
        if ticks % 15 == 0 { checkMotion() }
    }

    /// Snow restarts motion many times a day: try again if no data comes in.
    private func checkMotion() {
        guard canPause, !isPaused, elapsed - motionStartedAt > 15 else { return }
        if elapsed - (live?.streams[.deviceMotion]?.lastTime ?? 0) > 15 {
            motion.stop()
            startMotion?()
        }
    }

    private func logBattery() {
        guard let level = Self.battery() else { return }
        store?.append(.battery, [Sample(time: Date().timeIntervalSince(startDate), values: [level])])
    }

    /// Battery level 0...1, nil when unknown (simulator).
    static func battery() -> Double? {
        let device = WKInterfaceDevice.current()
        device.isBatteryMonitoringEnabled = true
        let level = device.batteryLevel
        return level >= 0 ? Double(level) : nil
    }
}
