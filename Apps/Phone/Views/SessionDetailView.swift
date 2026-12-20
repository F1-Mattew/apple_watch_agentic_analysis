import SwiftUI
import Core

/// Stats of one session, and export to CSV / Parquet.
struct SessionDetailView: View {
    let session: SessionManifest
    let directory: URL

    @State private var exported: [URL] = []
    @State private var exporting = false
    @State private var exportError: String?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    ReportView(session: session, directory: directory)
                } label: {
                    Label("Report", systemImage: "chart.bar.doc.horizontal")
                }
                NavigationLink {
                    SensorChartsView(session: session, directory: directory)
                } label: {
                    Label("Sensor charts", systemImage: "waveform.path.ecg")
                }
                NavigationLink {
                    ChatView(session: session, directory: directory)
                } label: {
                    Label("Ask the agent", systemImage: "sparkles")
                }
            }

            Section {
                LabeledContent("Mode", value: session.plan.mode.title)
                LabeledContent("Duration", value: Duration.seconds(session.duration ?? 0).formatted(.time(pattern: .hourMinuteSecond)))
                LabeledContent("Size", value: String(format: "%.1f MB", Double(session.totalBytes) / 1_000_000))
                if let drain = session.batteryPerHour {
                    LabeledContent("Battery", value: String(format: "%.1f %%/h", drain))
                }
                LabeledContent("Gaps", value: "\(session.totalGaps)")
                LabeledContent("Transfer") { TransferBadge(directory: directory) }
            }

            Section("Streams") {
                ForEach(SensorKind.allCases, id: \.self) { kind in
                    if let stats = session.streams[kind] {
                        LabeledContent(kind.rawValue, value: String(format: "%d · %.0f Hz", stats.sampleCount, stats.meanHz))
                    }
                }
            }

            if !session.markers.isEmpty {
                Section("Marks") {
                    ForEach(Array(session.markers.enumerated()), id: \.offset) { _, marker in
                        LabeledContent(marker.label ?? "Mark", value: Duration.seconds(marker.time).formatted(.time(pattern: .minuteSecond)))
                    }
                }
            }

            Section {
                Button {
                    Task { await export() }
                } label: {
                    if exporting {
                        ProgressView()
                    } else {
                        Label("Export CSV + Parquet", systemImage: "square.and.arrow.down")
                    }
                }
                .disabled(exporting)

                if !exported.isEmpty {
                    ShareLink(items: exported) {
                        Label("Share \(exported.count) files", systemImage: "square.and.arrow.up")
                    }
                }
            } footer: {
                Text(exportError ?? "Files are also in the Files app, under On My iPhone > AgenticWatch > Exports.")
            }
        }
        .navigationTitle(session.displayName)
    }

    private func export() async {
        exporting = true
        defer { exporting = false }
        let session = session
        let directory = directory
        do {
            // Large sessions take a few seconds, so stay off the main thread.
            exported = try await Task.detached {
                try SessionLibrary.export(session, from: directory)
            }.value
            exportError = nil
        } catch {
            exportError = error.localizedDescription
        }
    }
}
