import SwiftUI
import Core

/// During a session: swipe between End, live values and the Mark button.
struct RecordingView: View {
    @EnvironmentObject private var recorder: RecordingController
    @State private var page = 1

    var body: some View {
        TabView(selection: $page) {
            ControlsPage().tag(0)
            Group {
                if recorder.isPaused { PausedPage() } else { MetricsPage() }
            }
            .tag(1)
            MarkPage().tag(2)
        }
        .tabViewStyle(.page)
    }
}

private struct ControlsPage: View {
    @EnvironmentObject private var recorder: RecordingController
    @State private var confirmEnd = false

    var body: some View {
        VStack(spacing: 8) {
            if recorder.canPause { PauseButton() }
            Button(role: .destructive) {
                confirmEnd = true
            } label: {
                Label("End", systemImage: "stop.fill")
                    .frame(maxWidth: .infinity)
            }
            .tint(.red)
        }
        // A sleeve or a wet screen must not end the day.
        .confirmationDialog("End the session?", isPresented: $confirmEnd) {
            Button("End", role: .destructive) {
                Task { await recorder.stop() }
            }
        }
    }
}

private struct PauseButton: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        Button {
            recorder.togglePause()
        } label: {
            Label(recorder.isPaused ? "Resume" : "Pause", systemImage: recorder.isPaused ? "play.fill" : "pause.fill")
                .frame(maxWidth: .infinity)
        }
        .tint(recorder.isPaused ? .green : .yellow)
    }
}

/// On the lift: how the last run went.
private struct PausedPage: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        let m = recorder.metrics
        VStack(alignment: .leading, spacing: 2) {
            Label(m.phase == .lift ? "Lift" : "Paused", systemImage: m.phase == .lift ? "cablecar.fill" : "pause.fill")
                .font(.caption)
                .foregroundStyle(.yellow)
            if let run = m.runs.last {
                Text("Run \(m.runs.count) · \(Int(run.drop)) m")
                    .font(.system(.title3, design: .rounded).bold())
                Text(String(format: "%.0f km/h%@", run.topSpeed * 3.6, isBest(run, in: m.runs) ? " · best!" : ""))
                    .foregroundStyle(.green)
                Text(Duration.seconds(run.duration).formatted(.time(pattern: .minuteSecond))
                    + (run.bestAir > 0 ? String(format: " · air %.1f s", run.bestAir) : ""))
                Text("Total \(Int(m.drop)) m")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Starts again on the way down")
                    .font(.caption)
            }
            Spacer(minLength: 2)
            PauseButton()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Fastest run of the day, once there is something to compare.
    private func isBest(_ run: SnowRun, in runs: [SnowRun]) -> Bool {
        runs.count > 1 && run.topSpeed > (runs.dropLast().map(\.topSpeed).max() ?? 0)
    }
}

/// Live values chosen in the start screen. The first one is the biggest.
private struct MetricsPage: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        let fields = recorder.liveSettings.fields
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(fields.enumerated()), id: \.element) { index, field in
                Label {
                    Text(field.format(recorder.metrics, elapsed: recorder.elapsed))
                        .monospacedDigit()
                } icon: {
                    Image(systemName: field.symbol)
                }
                .font(index == 0 ? .system(.title2, design: .rounded) : .system(.body, design: .rounded))
                .foregroundStyle(Self.color(field))
            }
            if let live = recorder.live {
                // Quick check that every stream is flowing.
                Text(live.streamSummary)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func color(_ field: LiveField) -> Color {
        switch field {
        case .elapsed: .yellow
        case .heartRate: .red
        case .sprints, .jumps, .bestJump, .runs, .drop, .air: .green
        default: .primary
        }
    }
}

private struct MarkPage: View {
    @EnvironmentObject private var recorder: RecordingController
    /// Text shown in green for a moment after a press.
    @State private var confirmation: String?
    @State private var note: PendingNote?

    var body: some View {
        VStack(spacing: 8) {
            Button {
                guard let index = recorder.mark() else { return }
                confirmation = "Marked #\(index + 1)"
            } label: {
                Label(confirmation ?? "Mark", systemImage: confirmation == nil ? "flag.fill" : "checkmark.circle.fill")
                    .font(.title3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .tint(confirmation == nil ? .blue : .green)

            // Marks the moment first, so the time is right even if typing is slow.
            Button {
                guard let index = recorder.mark() else { return }
                note = PendingNote(id: index, time: recorder.live?.markers[index].time ?? 0)
            } label: {
                Label("Annotate", systemImage: "text.bubble.fill")
                    .frame(maxWidth: .infinity)
            }
            .tint(.orange)
        }
        .animation(.easeOut(duration: 0.15), value: confirmation)
        // Back to normal after 1.5 s. A new press restarts the delay.
        .task(id: confirmation) {
            guard confirmation != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { confirmation = nil }
        }
        .sheet(item: $note) { note in
            NoteSheet(note: note) { text in
                recorder.annotate(markerAt: note.id, label: text)
                confirmation = "Note saved"
            }
        }
    }
}

/// A marker waiting for its note. `id` is the marker's index.
private struct PendingNote: Identifiable {
    let id: Int
    let time: Double
}

private struct NoteSheet: View {
    let note: PendingNote
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 8) {
            Text("Marked at \(Duration.seconds(note.time).formatted(.time(pattern: .minuteSecond)))")
                .font(.caption)
                .foregroundStyle(.secondary)
            // Opens the watch keyboard, with dictation.
            TextFieldLink(prompt: Text("Note")) {
                Label("Speak or type", systemImage: "mic.fill")
                    .frame(maxWidth: .infinity)
            } onSubmit: { text in
                onSave(text)
                dismiss()
            }
            .tint(.orange)
        }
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
