import SwiftUI
import StepCore

struct ActivityView: View {
    @EnvironmentObject var model: Workspace
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Activity").font(.largeTitle.bold())
            let entries = model.activity.filter {
                model.search.isEmpty || $0.title.localizedCaseInsensitiveContains(model.search)
            }
            if entries.isEmpty { Text("No activity to show.").foregroundStyle(.secondary) }
            LazyVStack(spacing: 9) {
                ForEach(entries) { entry in
                    Button { model.sheet = .log(entry) } label: {
                        HStack(spacing: 14) {
                            if model.live.contains(entry.id) { ProgressView().controlSize(.small).frame(width: 24) }
                            else if let status = entry.status {
                                Image(systemName: status == 0 ? "checkmark.circle" : "exclamationmark.circle")
                                    .foregroundStyle(status == 0 ? Color.green : .orange).frame(width: 24)
                            } else { Image(systemName: "clock").frame(width: 24) }
                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.title).fontWeight(.medium).lineLimit(1)
                                let name = model.bottles.first { $0.id == entry.bottle }?.name ?? "Setup"
                                let state = model.live.contains(entry.id) ? "Running" : entry.status.map { "Exit code \($0)" } ?? "Previous session"
                                Text("\(name)  ·  \(state)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }.padding(15).contentShape(Rectangle())
                    }.buttonStyle(.plain).modifier(BorderCard())
                }
            }
        }
    }
}

struct LogView: View {
    @EnvironmentObject var model: Workspace
    let entry: Session
    @State var output = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(entry.title).font(.title2.bold())
            Text(entry.date.formatted()).foregroundStyle(.secondary)
            if let detail = model.activity.first(where: { $0.id == entry.id })?.detail { Text(detail).foregroundStyle(.orange) }
            ScrollView {
                Text(output.isEmpty ? "No console output." : output)
                    .font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }.frame(height: 310).background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            HStack {
                Button("Show log in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.library.output(entry)]) }
                Text("Last 64 KB").foregroundStyle(.secondary).font(.caption)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 630)
            .task {
                repeat {
                    output = model.library.tail(entry)
                    if !model.live.contains(entry.id) { break }
                    try? await Task.sleep(for: .seconds(1))
                } while !Task.isCancelled
            }
    }
    @Environment(\.dismiss) private var dismiss
}
