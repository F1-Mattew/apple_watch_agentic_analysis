import SwiftUI
import Charts
import Core

/// The same charts for every session: each recorded sensor over time.
struct SensorChartsView: View {
    let session: SessionManifest
    let directory: URL

    @State private var charts: [ChartSeries]?
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            if let charts {
                LazyVStack(spacing: 12) {
                    if charts.isEmpty {
                        ContentUnavailableView("No sensor data", systemImage: "waveform.path.ecg",
                                               description: Text("Raw data is still on its way from the watch, or was not kept."))
                    }
                    ForEach(charts) { SensorChartCard(chart: $0, marks: session.markers) }
                }
                .padding()
            } else if let loadError {
                ContentUnavailableView("Could not read the session", systemImage: "exclamationmark.triangle",
                                       description: Text(loadError))
            } else {
                ProgressView("Loading…").padding(.top, 40)
            }
        }
        .navigationTitle("Sensor charts")
        .task { await load() }
    }

    private func load() async {
        let directory = directory
        do {
            // Large sessions take a moment: stay off the main thread.
            charts = try await Task.detached {
                SensorCharts.make(try SessionData.load(from: directory))
            }.value
        } catch {
            loadError = error.localizedDescription
        }
    }
}

/// One sensor: line over time in minutes, with marks as dashed lines.
private struct SensorChartCard: View {
    let chart: ChartSeries
    let marks: [Marker]

    private var points: [(minute: Double, value: Double)] {
        zip(chart.times, chart.values).map { ($0 / 60, $1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(chart.title).font(.subheadline.bold())
                Spacer()
                if let min = chart.values.min(), let max = chart.values.max() {
                    Text("\(format(min))–\(format(max)) \(chart.unit)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(points, id: \.minute) { p in
                    LineMark(x: .value("Time", p.minute), y: .value(chart.unit, p.value))
                        .interpolationMethod(.linear)
                }
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    RuleMark(x: .value("Mark", mark.time / 60))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.orange)
                }
            }
            .chartXAxisLabel("min")
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 140)
        }
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func format(_ v: Double) -> String {
        abs(v) >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
}
