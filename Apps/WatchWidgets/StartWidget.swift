import AppIntents
import SwiftUI
import WidgetKit
import Core

/// Which activity the complication starts.
struct StartWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Start"
    static let description = IntentDescription("Starts a session in one tap.")

    @Parameter(title: "Activity", default: .football)
    var activity: ActivityOption
}

struct StartEntry: TimelineEntry {
    let date: Date
    let activity: ActivityOption
}

/// The widget never changes: one entry, no refresh.
struct StartProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StartEntry {
        StartEntry(date: .now, activity: .football)
    }

    func snapshot(for configuration: StartWidgetIntent, in context: Context) async -> StartEntry {
        StartEntry(date: .now, activity: configuration.activity)
    }

    func timeline(for configuration: StartWidgetIntent, in context: Context) async -> Timeline<StartEntry> {
        Timeline(entries: [StartEntry(date: .now, activity: configuration.activity)], policy: .never)
    }

    /// The watch has no widget editor: offer one widget per activity.
    func recommendations() -> [AppIntentRecommendation<StartWidgetIntent>] {
        ActivityOption.allCases.map { option in
            let intent = StartWidgetIntent()
            intent.activity = option
            // Plain string: WidgetKit crashes on localized text with a value inside.
            let label: String = "Start " + option.kind.title
            return AppIntentRecommendation(intent: intent, description: label)
        }
    }
}

struct StartWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StartEntry

    var body: some View {
        let kind = entry.activity.kind
        content(kind)
            .containerBackground(.green.gradient, for: .widget)
            .widgetURL(URL(string: "agenticwatch://start/\(kind.rawValue)"))
    }

    @ViewBuilder
    private func content(_ kind: ActivityKind) -> some View {
        switch family {
        case .accessoryRectangular:
            HStack {
                Image(systemName: kind.symbol).font(.title2)
                VStack(alignment: .leading) {
                    Text("Start").font(.headline)
                    Text(kind.title).font(.caption)
                }
                Spacer()
            }
        case .accessoryInline:
            Label("Start \(kind.title)", systemImage: "play.fill")
        case .accessoryCorner:
            Image(systemName: kind.symbol)
                .font(.title2)
                .widgetLabel("Start")
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: kind.symbol).font(.title2)
            }
        }
    }
}

struct StartWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "start", intent: StartWidgetIntent.self, provider: StartProvider()) { entry in
            StartWidgetView(entry: entry)
        }
        .configurationDisplayName("Start session")
        .description("One tap to start recording.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

@main
struct WatchWidgets: WidgetBundle {
    var body: some Widget {
        StartWidget()
    }
}
