import SwiftUI
import Core

/// Ask a question about a session; the agent answers with cards you can keep.
struct ChatView: View {
    @StateObject private var chat: AgentChat
    @State private var draft = ""
    @State private var hasKey = AgentConfig.isReady
    @FocusState private var focused: Bool

    init(session: SessionManifest, directory: URL) {
        _chat = StateObject(wrappedValue: AgentChat(session: session, directory: directory))
    }

    var body: some View {
        VStack(spacing: 0) {
            if hasKey {
                messages
                inputBar
            } else {
                ContentUnavailableView {
                    Label("No API key", systemImage: "key")
                } description: {
                    Text("Pick a provider and add your key. Gemini and Groq have free keys. The key stays in this iPhone's Keychain.")
                } actions: {
                    NavigationLink("Open agent settings") { AgentSettingsView() }
                }
            }
        }
        .navigationTitle("Ask the agent")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { hasKey = AgentConfig.isReady }
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if chat.entries.isEmpty { examples }
                    ForEach(chat.entries) { entry in
                        row(entry).id(entry.id)
                    }
                    if chat.busy {
                        ProgressView().frame(maxWidth: .infinity).id("busy")
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chat.entries.count) {
                withAnimation { proxy.scrollTo(chat.entries.last?.id, anchor: .bottom) }
            }
        }
    }

    /// Tapping an example fills the text field.
    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Try for example").font(.subheadline).foregroundStyle(.secondary)
            ForEach(Self.examples(for: chat.session.plan.activity), id: \.self) { q in
                Button(q) { draft = q; focused = true }
                    .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: AgentChat.Entry) -> some View {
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
        case .card(let spec, let value, let explanation):
            VStack(alignment: .leading, spacing: 6) {
                if let value {
                    CardView(result: CardResult(spec: spec, value: .success(value)))
                }
                if let explanation {
                    Text(explanation).font(.caption).foregroundStyle(.secondary)
                }
                Button {
                    chat.keep(spec)
                } label: {
                    if chat.kept.contains(spec.id) {
                        Label("Kept in report", systemImage: "checkmark")
                    } else {
                        Label("Keep this card", systemImage: "plus.rectangle.on.rectangle")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(chat.kept.contains(spec.id))
            }
        }
    }

    /// Voice works through the keyboard's dictation button.
    private var inputBar: some View {
        HStack(alignment: .bottom) {
            TextField("Ask about this session", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
            Button {
                let q = draft
                draft = ""
                Task { await chat.ask(q) }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .disabled(chat.busy || draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding()
        .background(.bar)
    }

    static func examples(for activity: ActivityKind) -> [String] {
        switch activity {
        case .football: ["How many sprints above 25 km/h?", "Distance in each half?"]
        case .basketball: ["How many jumps above 40 cm?", "Time in each heart rate zone?"]
        case .snow: ["Which run was the fastest?", "What was my average heart rate while riding?"]
        case .free: ["What was my average heart rate?", "How long was I above 150 bpm?"]
        }
    }
}
