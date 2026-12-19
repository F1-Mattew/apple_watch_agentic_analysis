import SwiftUI
import Core

/// Saved sessions, with the numbers needed to measure battery and volume.
struct SessionsListView: View {
    @State private var sessions: [SessionManifest] = []

    var body: some View {
        List {
            if sessions.isEmpty {
                Text("No sessions yet").foregroundStyle(.secondary)
            }
            ForEach(sessions) { session in
                NavigationLink {
                    SessionDetailView(manifest: session)
                } label: {
                    VStack(alignment: .leading) {
                        Text(session.plan.activity.title)
                        Text(session.startDate.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete(perform: delete)
        }
        .navigationTitle("Sessions")
        .onAppear(perform: reload)
    }

    private func reload() {
        sessions = SessionStore.list(root: RecordingController.sessionsRoot)
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            try? SessionStore.delete(id: sessions[index].id, root: RecordingController.sessionsRoot)
        }
        reload()
    }
}

struct SessionDetailView: View {
    let manifest: SessionManifest

    var body: some View {
        List {
            Section {
                LabeledContent("Mode", value: manifest.plan.mode.title)
                LabeledContent("Duration", value: Duration.seconds(manifest.duration ?? 0).formatted(.time(pattern: .hourMinuteSecond)))
                LabeledContent("Size", value: manifest.totalBytes.megabytes)
                if let perHour = manifest.megabytesPerHour {
                    LabeledContent("Per hour", value: String(format: "%.0f MB", perHour))
                }
                if let drain = manifest.batteryPerHour {
                    LabeledContent("Battery", value: String(format: "%.1f %%/h", drain))
                }
                LabeledContent("Marks", value: "\(manifest.markers.count)")
                LabeledContent("Gaps", value: "\(manifest.totalGaps)")
            }
            if !manifest.markers.isEmpty {
                Section("Marks") {
                    ForEach(Array(manifest.markers.enumerated()), id: \.offset) { index, marker in
                        VStack(alignment: .leading) {
                            Text(marker.label ?? "Mark \(index + 1)")
                            Text(Duration.seconds(marker.time).formatted(.time(pattern: .minuteSecond)))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Streams") {
                ForEach(SensorKind.allCases, id: \.self) { kind in
                    if let stats = manifest.streams[kind] {
                        VStack(alignment: .leading) {
                            Text(kind.rawValue)
                            Text(String(format: "%.0f Hz · %d gaps · max %.2f s", stats.meanHz, stats.gapCount, stats.maxGap))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !manifest.errors.isEmpty {
                Section("Errors") {
                    ForEach(manifest.errors, id: \.self) { Text($0).font(.caption2) }
                }
            }
        }
        .navigationTitle(manifest.plan.activity.title)
    }
}

extension SessionManifest {
    var megabytesPerHour: Double? {
        guard let duration, duration > 60 else { return nil }
        return Double(totalBytes) / 1_000_000 / (duration / 3600)
    }
}
