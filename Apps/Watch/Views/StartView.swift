import SwiftUI
import Core

/// Pick the capture mode, then start. The mode is remembered per activity.
struct StartView: View {
    let activity: ActivityKind
    @EnvironmentObject private var recorder: RecordingController
    @AppStorage private var modeRaw: String

    init(activity: ActivityKind) {
        self.activity = activity
        _modeRaw = AppStorage(wrappedValue: activity.defaultMode.rawValue, "mode.\(activity.rawValue)")
    }

    private var mode: CaptureMode {
        CaptureMode(rawValue: modeRaw) ?? activity.defaultMode
    }

    private var batteryLow: Bool {
        (RecordingController.battery() ?? 1) < 0.2
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                // Tap to cycle through the modes.
                Button {
                    modeRaw = mode.next.rawValue
                } label: {
                    VStack {
                        Text(mode.title).font(.headline)
                        Text(mode.rateSummary).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }

                if batteryLow && mode != .economy {
                    Button("Low battery: use Economy") {
                        modeRaw = CaptureMode.economy.rawValue
                    }
                    .tint(.orange)
                }

                Button {
                    Task { await recorder.start(activity: activity, mode: mode) }
                } label: {
                    Label("Start", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .tint(.green)
                .disabled(isStarting)
            }
        }
        .navigationTitle(activity.title)
    }

    private var isStarting: Bool {
        if case .starting = recorder.state { return true }
        return false
    }
}

extension CaptureMode {
    var next: CaptureMode {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// e.g. "800 Hz · 200 Hz"
    var rateSummary: String {
        let accel = accelerometerHz.map { "Accel \($0) Hz · " } ?? ""
        return accel + "Motion \(deviceMotionHz) Hz"
    }
}
