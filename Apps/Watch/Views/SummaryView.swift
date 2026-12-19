import SwiftUI
import Core

/// Three-line summary shown right after a session.
struct SummaryView: View {
    let manifest: SessionManifest
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(manifest.plan.activity.title).font(.headline)
                Text(Duration.seconds(manifest.duration ?? 0).formatted(.time(pattern: .hourMinuteSecond)))
                Text("\(manifest.totalBytes.megabytes) · \(manifest.totalGaps) gaps")
                if let drain = manifest.batteryPerHour {
                    Text(String(format: "Battery %.0f %%/h", drain))
                }
                Text("Analysis on iPhone soon")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Button("Done") { recorder.reset() }
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
