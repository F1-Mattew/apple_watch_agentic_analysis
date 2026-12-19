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
