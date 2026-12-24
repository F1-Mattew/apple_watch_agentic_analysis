import SwiftUI
import Core

/// Live settings per session type, saved in UserDefaults. Defaults come from the type.
enum LiveSettingsStore {
    /// Built-ins keep the key used before custom types existed.
    private static func key(_ type: SessionType) -> String {
        "live.\(type.isBuiltIn ? type.base.rawValue : type.id)"
    }

    static func load(_ type: SessionType) -> LiveSettings {
        guard let data = UserDefaults.standard.data(forKey: key(type)),
              let settings = try? JSONDecoder().decode(LiveSettings.self, from: data) else {
            return type.live
        }
        return settings
    }

    static func save(_ settings: LiveSettings, for type: SessionType) {
        UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: key(type))
    }
}

/// Pick up to 4 values for the live screen, and the alerts.
struct LiveSettingsView: View {
    let type: SessionType
    @State private var settings: LiveSettings

    static let maxFields = 4
    private static let limits = Array(stride(from: 140, through: 200, by: 5))

    init(type: SessionType) {
        self.type = type
        _settings = State(initialValue: LiveSettingsStore.load(type))
    }

    private var available: [LiveField] {
        LiveField.allCases.filter { (type.gps || !$0.needsGPS) && (type.base == .snow || !$0.snowOnly) }
    }

    var body: some View {
        List {
            Section {
                ForEach(available, id: \.self) { field in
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
                Toggle("Tap on each sprint/jump", isOn: $settings.hapticOnEvent)
            }

            Button("Reset") { settings = type.live }
        }
        .navigationTitle("Live values")
        .onChange(of: settings) { LiveSettingsStore.save(settings, for: type) }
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
