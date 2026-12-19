import SwiftUI
import Core

/// Live settings per activity, saved in UserDefaults.
enum LiveSettingsStore {
    private static func key(_ activity: ActivityKind) -> String { "live.\(activity.rawValue)" }

    static func load(_ activity: ActivityKind) -> LiveSettings {
        guard let data = UserDefaults.standard.data(forKey: key(activity)),
              let settings = try? JSONDecoder().decode(LiveSettings.self, from: data) else {
            return .defaults(for: activity)
        }
        return settings
    }

    static func save(_ settings: LiveSettings, for activity: ActivityKind) {
        UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: key(activity))
    }
}

/// Pick up to 4 values for the live screen, and the alerts.
struct LiveSettingsView: View {
    let activity: ActivityKind
    @State private var settings: LiveSettings

    static let maxFields = 4
    private static let limits = Array(stride(from: 140, through: 200, by: 5))

    init(activity: ActivityKind) {
        self.activity = activity
        _settings = State(initialValue: LiveSettingsStore.load(activity))
    }

    var body: some View {
        List {
            Section {
                ForEach(LiveField.available(for: activity), id: \.self) { field in
                    Button {
                        toggle(field)
                    } label: {
                        HStack {
                            Label(field.title, systemImage: field.symbol)
                            Spacer()
                            if settings.fields.contains(field) {
                                Image(systemName: "checkmark").foregroundStyle(.green)
                            }
                        }
                    }
                }
            } header: {
                Text("Values (max \(Self.maxFields))")
            }

            Section("Alerts") {
                Picker("Heart rate above", selection: $settings.heartRateLimit) {
                    Text("Off").tag(Int?.none)
                    ForEach(Self.limits, id: \.self) { Text("\($0) bpm").tag(Int?.some($0)) }
                }
                Toggle(activity == .basketball ? "Tap on each jump" : "Tap on each sprint/jump", isOn: $settings.hapticOnEvent)
            }

            Button("Reset") { settings = .defaults(for: activity) }
        }
        .navigationTitle("Live values")
        .onChange(of: settings) { LiveSettingsStore.save(settings, for: activity) }
    }

    /// Keeps the fields in the catalog order.
    private func toggle(_ field: LiveField) {
        var selected = Set(settings.fields)
        if selected.contains(field) {
            guard selected.count > 1 else { return }
            selected.remove(field)
        } else {
            guard selected.count < Self.maxFields else { return }
            selected.insert(field)
        }
        settings.fields = LiveField.allCases.filter(selected.contains)
    }
}
