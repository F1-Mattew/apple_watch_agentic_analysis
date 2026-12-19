import SwiftUI
import Core

/// Describe a sport; the agent proposes a session type you can save.
struct DesignerView: View {
    @StateObject private var chat = DesignerChat()
    @State private var draft = ""
    @State private var ready = AgentConfig.isReady

    var body: some View {
        VStack(spacing: 0) {
            if ready {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if chat.entries.isEmpty { examples }
                            ForEach(chat.entries) { row($0).id($0.id) }
                            if chat.busy { ProgressView().frame(maxWidth: .infinity) }
                        }
                        .padding()
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: chat.entries.count) {
                        withAnimation { proxy.scrollTo(chat.entries.last?.id, anchor: .bottom) }
                    }
                }
                inputBar
            } else {
                ContentUnavailableView {
                    Label("No agent yet", systemImage: "key")
                } description: {
                    Text("Pick a provider and add your key. Gemini and Groq have free keys.")
                } actions: {
                    NavigationLink("Open agent settings") { AgentSettingsView() }
                }
            }
        }
        .navigationTitle("New session type")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { ready = AgentConfig.isReady }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Describe your session, for example").font(.subheadline).foregroundStyle(.secondary)
            ForEach(Self.examples, id: \.self) { q in
                Button(q) { draft = q }.buttonStyle(.bordered)
            }
        }
    }

    static let examples = [
        "Five-a-side football. Live: heart rate, sprints and distance. After: sprints per half and top speed.",
        "Tennis. Live: time and heart rate. After: number of hard swings and effort/rest time.",
        "Interval running outside. Buzz above 180 bpm. After: time in heart rate zones.",
    ]

    @ViewBuilder
    private func row(_ entry: DesignerChat.Entry) -> some View {
        switch entry.kind {
        case .user(let text):
            Text(text)
                .padding(10)
                .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .assistant(let text):
            Text(text)
        case .error(let text):
            Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .proposal(let type):
            VStack(alignment: .leading, spacing: 8) {
                Label(type.name, systemImage: type.symbol).font(.headline)
                Text("\(type.mode.title) · GPS \(type.gps ? "on" : "off")")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Live: " + type.live.fields.map(\.title).joined(separator: ", "))
                    .font(.subheadline)
                Text("Cards: " + type.cards.map(\.display.title).joined(separator: ", "))
                    .font(.subheadline)
                Button {
                    chat.save(type)
                } label: {
                    if chat.saved.contains(type.id) {
                        Label("Saved, sent to the watch", systemImage: "checkmark")
                    } else {
                        Label("Save", systemImage: "square.and.arrow.down")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(chat.saved.contains(type.id))
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom) {
            TextField("Describe your session", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
            Button {
                let text = draft
                draft = ""
                Task { await chat.ask(text) }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .disabled(chat.busy || draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding()
        .background(.bar)
    }
}
