import SwiftUI
import Core

/// During a session: swipe between End, live values and the Mark button.
struct RecordingView: View {
    @EnvironmentObject private var recorder: RecordingController
    @State private var page = 1

    var body: some View {
        TabView(selection: $page) {
            ControlsPage().tag(0)
            MetricsPage().tag(1)
            MarkPage().tag(2)
        }
        .tabViewStyle(.page)
    }
}

private struct ControlsPage: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        Button(role: .destructive) {
            Task { await recorder.stop() }
        } label: {
            Label("End", systemImage: "stop.fill")
                .frame(maxWidth: .infinity)
        }
        .tint(.red)
    }
}

private struct MetricsPage: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Duration.seconds(recorder.elapsed).formatted(.time(pattern: .hourMinuteSecond)))
                .font(.system(.title, design: .rounded).monospacedDigit())
                .foregroundStyle(.yellow)

            Label(recorder.heartRate.map { "\(Int($0)) bpm" } ?? "-- bpm", systemImage: "heart.fill")
                .foregroundStyle(.red)

            if let live = recorder.live {
                Text("\(live.markers.count) marks · \(live.totalBytes.megabytes)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                // Quick check that every stream is flowing.
                Text(live.streamSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MarkPage: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        Button {
            recorder.mark()
        } label: {
            Label("Mark", systemImage: "flag.fill")
                .font(.title2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .tint(.blue)
    }
}

extension SessionManifest {
    /// e.g. "A 800 · M 200 · HR 12 · GPS 60"
    var streamSummary: String {
        let short: [(SensorKind, String)] = [
            (.accelerometer, "A"), (.deviceMotion, "M"), (.heartRate, "HR"),
            (.location, "GPS"), (.altitude, "Baro"), (.heading, "Cmp"),
        ]
        return short.compactMap { kind, label in
            streams[kind].map { "\(label) \($0.sampleCount)" }
        }
        .joined(separator: " · ")
    }
}

extension Int {
    /// Bytes as "12.3 MB".
    var megabytes: String {
        String(format: "%.1f MB", Double(self) / 1_000_000)
    }
}
