import SwiftUI
import Charts
import Core

/// Session report: runs the default cards and the ones kept from the agent.
struct ReportView: View {
    let session: SessionManifest
    let directory: URL

    @State private var data: SessionData?
    @State private var results: [CardResult]?
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            if let results {
                LazyVStack(spacing: 12) {
                    if results.isEmpty {
                        ContentUnavailableView("No cards yet", systemImage: "rectangle.stack",
                                               description: Text("Free sessions have no default cards. Ask the agent for one."))
                    }
                    ForEach(results) { result in
                        CardView(result: result)
                            .contextMenu {
                                if result.isUserCard {
                                    Button("Remove card", systemImage: "trash", role: .destructive) { remove(result.spec) }
                                }
                            }
                    }
                    NavigationLink {
                        ChatView(session: session, directory: directory)
                    } label: {
                        Label("Ask the agent for a new card", systemImage: "sparkles")
                    }
                    .padding(.top, 8)
                }
                .padding()
            } else if let loadError {
                ContentUnavailableView("Could not read the session", systemImage: "exclamationmark.triangle",
                                       description: Text(loadError))
            } else {
                ProgressView("Analyzing…").padding(.top, 40)
            }
        }
        .navigationTitle("Report")
        // Runs again when coming back from the chat, to show kept cards.
        .task { await load() }
    }

    /// The session type's cards (or the activity's defaults), then the ones kept from the agent.
    private var specs: [AnalysisSpec] {
        let typeCards = session.sessionType.flatMap { SessionTypeLibrary.shared.type(id: $0.id)?.cards }
        return (typeCards ?? DefaultCards.cards(forSession: session.plan.activity)) + AgentConfig.userCards.load(session.plan.activity)
    }

    private func load() async {
        let directory = directory
        let specs = specs
        let cached = data
        do {
            // Reading an hour of 800 Hz data takes a moment: keep it off the main thread.
            let (loaded, cards) = try await Task.detached {
                let data = try cached ?? SessionData.load(from: directory)
                let cards = specs.map { spec in
                    CardResult(spec: spec, value: Result { try AnalysisEngine.run(spec, on: data) })
                }
                return (data, cards)
            }.value
            data = loaded
            results = cards
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func remove(_ spec: AnalysisSpec) {
        try? AgentConfig.userCards.remove(id: spec.id, activity: session.plan.activity)
        results?.removeAll { $0.id == spec.id }
    }
}

struct CardResult: Identifiable {
    let spec: AnalysisSpec
    let value: Result<AnalysisValue, Error>
    var id: String { spec.id }
    /// Kept from the agent, so the user can remove it.
    var isUserCard: Bool { spec.id.hasPrefix("user-") }
}

/// One card: a big number, a bar chart or a heat map.
struct CardView: View {
    let result: CardResult

    private var display: AnalysisSpec.Display { result.spec.display }
    private var scale: Double { display.scale ?? 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(display.title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            switch result.value {
            case .success(let value):
                content(value)
            case .failure:
                // Usually a sensor that was off for this session.
                Text("No data").foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func content(_ value: AnalysisValue) -> some View {
        switch value {
        case .number(let n):
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(format(n * scale)).font(.largeTitle.bold().monospacedDigit())
                if let unit = display.unit { Text(unit).foregroundStyle(.secondary) }
            }
        case .groups(let groups):
            Chart(groups, id: \.label) { g in
                BarMark(x: .value("Value", g.value * scale), y: .value("Group", g.label))
                    .annotation(position: .trailing) {
                        Text(format(g.value * scale) + (display.unit.map { " \($0)" } ?? ""))
                            .font(.caption)
                    }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(groups.count) * 36 + 10)
        case .grid(let grid):
            HeatmapView(grid: grid)
        case .events(let events):
            Text("\(events.count) events").font(.title2.bold())
        case .segments(let segments):
            Text("\(segments.count) segments").font(.title2.bold())
        case .series(let s):
            Text("\(s.values.count) samples").font(.title2.bold())
        }
    }

    private func format(_ v: Double) -> String {
        abs(v) >= 100 || v == v.rounded() ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
}

/// Field drawn as a grid, warmer where more time was spent.
struct HeatmapView: View {
    let grid: FieldGrid

    var body: some View {
        let maxValue = grid.cells.flatMap { $0 }.max() ?? 0
        Canvas { context, size in
            let rows = grid.cells.count
            let cols = grid.cells.first?.count ?? 0
            guard rows > 0, cols > 0 else { return }
            let w = size.width / CGFloat(cols)
            let h = size.height / CGFloat(rows)
            for r in 0..<rows {
                for c in 0..<cols {
                    let t = maxValue > 0 ? grid.cells[r][c] / maxValue : 0
                    let rect = CGRect(x: CGFloat(c) * w, y: CGFloat(r) * h, width: w, height: h)
                    context.fill(Path(rect), with: .color(color(t)))
                }
            }
            context.stroke(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.6)), lineWidth: 2)
        }
        .aspectRatio(CGFloat(grid.cells.first?.count ?? 3) / CGFloat(max(grid.cells.count, 1)), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    /// Green (never there) to red (most time).
    private func color(_ t: Double) -> Color {
        t == 0 ? Color.green.opacity(0.35) : Color(hue: 0.33 * (1 - t), saturation: 0.9, brightness: 0.9)
    }
}
