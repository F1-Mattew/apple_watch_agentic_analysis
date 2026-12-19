import SwiftUI
import Core

/// Pick the capture mode, then start. The mode is remembered per session type.
struct StartView: View {
    let type: SessionType
    @EnvironmentObject private var recorder: RecordingController
    @AppStorage private var modeRaw: String
    @State private var field: FieldCalibration?

    init(type: SessionType) {
        self.type = type
        // Built-ins keep the key used before custom types existed.
        let key = "mode.\(type.isBuiltIn ? type.base.rawValue : type.id)"
        _modeRaw = AppStorage(wrappedValue: type.mode.rawValue, key)
    }

    private var mode: CaptureMode {
        CaptureMode(rawValue: modeRaw) ?? type.mode
    }

    /// Field corners only make sense outdoors on a pitch.
    private var usesField: Bool { type.base == .football && type.gps }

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

                NavigationLink {
                    LiveSettingsView(type: type)
                } label: {
                    Label("Live values", systemImage: "gauge.with.dots.needle.33percent")
                        .frame(maxWidth: .infinity)
                }

                // Football: optional field corners, for the heat map.
                if usesField {
                    NavigationLink {
                        CalibrationView()
                    } label: {
                        Label(field == nil ? "Set field" : "Field set", systemImage: field == nil ? "square.dashed" : "checkmark.square")
                            .frame(maxWidth: .infinity)
                    }
                    if field != nil {
                        Button("Clear field") {
                            FieldStore.clear()
                            field = nil
                        }
                        .font(.caption2)
                    }
                }

                Button {
                    let calibration = usesField ? field : nil
                    Task { await recorder.start(type: type, mode: mode, calibration: calibration) }
                } label: {
                    Label("Start", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .tint(.green)
                .disabled(isStarting)
            }
        }
        .navigationTitle(type.name)
        .onAppear { field = FieldStore.load() }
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
