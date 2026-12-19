import SwiftUI
import Core

/// Every session type. New ones are designed with the agent and sent to the watch.
struct SessionTypesView: View {
    @ObservedObject private var library = SessionTypeLibrary.shared

    var body: some View {
        List {
            Section {
                NavigationLink {
                    DesignerView()
                } label: {
                    Label("New session type with the agent", systemImage: "sparkles")
                }
            }
            if !library.custom.isEmpty {
                Section("Yours") {
                    ForEach(library.custom) { type in
                        NavigationLink { SessionTypeDetail(type: type) } label: { SessionTypeRow(type: type) }
                    }
                    .onDelete { offsets in
                        offsets.map { library.custom[$0].id }.forEach(library.remove)
                    }
                }
            }
            Section("Built in") {
                ForEach(SessionType.builtIns) { type in
                    NavigationLink { SessionTypeDetail(type: type) } label: { SessionTypeRow(type: type) }
                }
            }
        }
        .navigationTitle("Session types")
    }
}

struct SessionTypeRow: View {
    let type: SessionType

    var body: some View {
        Label {
            VStack(alignment: .leading) {
                Text(type.name)
                Text("\(type.live.fields.count) live values · \(type.cards.count) cards")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: type.symbol)
        }
    }
}

/// What a session type records and shows.
struct SessionTypeDetail: View {
    let type: SessionType

    var body: some View {
        List {
            Section {
                LabeledContent("Capture", value: type.mode.title)
                LabeledContent("GPS", value: type.gps ? "On" : "Off")
                LabeledContent("Apple Health type", value: type.base.title)
                if let limit = type.live.heartRateLimit {
                    LabeledContent("Heart rate alert", value: "\(limit) bpm")
                }
            }
            Section("Live on the watch") {
                ForEach(type.live.fields, id: \.self) { Label($0.title, systemImage: $0.symbol) }
            }
            Section("Report cards") {
                ForEach(type.cards) { Text($0.display.title) }
            }
        }
        .navigationTitle(type.name)
    }
}
