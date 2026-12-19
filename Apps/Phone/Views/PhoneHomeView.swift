import SwiftUI
import Core

/// Home: sessions received from the watch.
struct PhoneHomeView: View {
    @StateObject private var library = SessionLibrary()

    var body: some View {
        NavigationStack {
            List {
                if library.sessions.isEmpty {
                    ContentUnavailableView(
                        "No sessions yet",
                        systemImage: "applewatch",
                        description: Text("Record on the watch. Sessions arrive here on their own.")
                    )
                }
                ForEach(library.sessions) { session in
                    NavigationLink {
                        SessionDetailView(session: session, directory: library.directory(of: session))
                    } label: {
                        SessionRow(session: session, directory: library.directory(of: session))
                    }
                }
                .onDelete { offsets in
                    offsets.map { library.sessions[$0] }.forEach(library.delete)
                }
            }
            .navigationTitle("Sessions")
            .toolbar {
                NavigationLink {
                    SessionTypesView()
                } label: {
                    Image(systemName: "square.stack.3d.up")
                }
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
            }
            .refreshable { library.reload() }
        }
    }
}

private struct SessionRow: View {
    let session: SessionManifest
    let directory: URL

    var body: some View {
        HStack {
            Label {
                VStack(alignment: .leading) {
                    Text(session.displayName)
                    Text(session.startDate.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: session.plan.activity.symbol)
            }
            Spacer()
            TransferBadge(directory: directory)
        }
    }
}

/// "12/40" while files arrive, a check mark when complete.
struct TransferBadge: View {
    let directory: URL

    var body: some View {
        if let progress = PhoneTransfer.progress(of: directory) {
            if progress.received == progress.expected {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Text("\(progress.received)/\(progress.expected)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        } else {
            ProgressView()
        }
    }
}

#Preview {
    PhoneHomeView()
}
