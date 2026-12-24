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
                if manifest.plan.activity == .snow {
                    let m = recorder.metrics
                    Text("\(m.runs.count) runs · \(Int(m.drop)) m down")
                        .foregroundStyle(.green)
                    Text(String(format: "Top %.0f km/h · air %.1f s", m.topSpeed * 3.6, m.bestAir))
                }
                Text("\(manifest.totalBytes.megabytes) · \(manifest.totalGaps) gaps")
                if let drain = manifest.batteryPerHour {
                    Text(String(format: "Battery %.0f %%/h", drain))
                }
                Text("Full report on the iPhone")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Button("Done") { recorder.reset() }
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
