import SwiftUI
import StepCore

struct ContentView: View {
    @EnvironmentObject var model: Workspace
    @State private var dropping = false
    @FocusState private var searching: Bool

    var body: some View {
        HStack(spacing: 0) {
            Sidebar().frame(width: 222)
            Divider()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    switch model.location {
                    case .bottle:
                        Text("Bottles").foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        Text(model.current?.name ?? "").fontWeight(.medium).lineLimit(1)
                    case .all: Text("All apps").fontWeight(.medium)
                    case .activity: Text("Activity").fontWeight(.medium)
                    }
                    Spacer()
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                        TextField(model.location == .activity ? "Search activity" : "Search apps", text: $model.search)
                            .textFieldStyle(.plain).focused($searching)
                        if !model.search.isEmpty {
                            Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                        } else {
                            Text("⌘F").font(.caption)
                        }
                    }.foregroundStyle(.secondary).padding(.horizontal, 10).frame(width: 196, height: 30)
                        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    Button { model.sheet = .new } label: {
                        Label("New bottle", systemImage: "plus")
                    }.buttonStyle(QuietButton()).disabled(model.pendingCreation != nil)
                }
                .padding(.horizontal, 27).frame(height: 62)
                .background(WindowDragGestureArea())
                Divider().opacity(0.55)
                if let pending = model.pendingCreation {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text("Setting up \(pending.name)…").fontWeight(.medium)
                        Text("The first launch can take a minute.").foregroundStyle(.secondary)
                        Spacer()
                    }.padding(14).background(Color.cobalt.opacity(0.08))
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if model.engine == nil && !model.checking && !model.bottles.isEmpty {
                            Button("Wine unavailable. Open settings…") { model.sheet = .runtime }
                                .buttonStyle(QuietButton())
                        }
                        if model.location == .activity {
                            ActivityView()
                        } else if model.bottles.isEmpty {
                            WelcomeView()
                        } else if case .bottle(let id) = model.location, let bottle = model.bottles.first(where: { $0.id == id }) {
                            BottleView(bottle: bottle).id(id)
                        } else {
                            AllAppsView()
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 28).padding(.top, 23).padding(.bottom, 34)
                }
            }.background(Color.surface)
        }
        .frame(minWidth: 925, minHeight: 660)
        .ignoresSafeArea(.container, edges: .top)
        .tint(.cobalt)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.probe() }
        .background(Button("Find") { searching = true }.keyboardShortcut("f").hidden())
        .dropDestination(for: URL.self) { urls, _ in
            guard let file = urls.first else { return false }
            model.openFile(file)
            return true
        } isTargeted: { dropping = $0 }
        .overlay {
            if dropping {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(.regularMaterial)
                    RoundedRectangle(cornerRadius: 14).stroke(Color.cobalt, style: .init(lineWidth: 3, dash: [9,5]))
                    Label("Drop a Windows app or installer", systemImage: "arrow.down.doc").font(.title2.bold())
                }.padding(12).allowsHitTesting(false)
            }
        }
        .sheet(item: $model.sheet) { panel in
            Group {
                switch panel {
                case .new: BottleEditor()
                case .settings(let item): BottleEditor(existing: item)
                case .shortcut(let id, let item, let intent): ShortcutEditor(bottleID: id, item: item, mode: intent)
                case .runtime: RuntimeView()
                case .log(let entry): LogView(entry: entry)
                }
            }.environmentObject(model)
        }
        .alert("StepUp", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") { model.problem = nil }
        } message: { Text(model.problem ?? "") }
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { model.confirmation != nil }, set: { if !$0 { model.confirmation = nil } }), titleVisibility: .visible, presenting: model.confirmation) { action in
            switch action {
            case .stop(let item):
                Button("Stop all apps in \(item.name)", role: .destructive) { model.stop(item) }
            case .delete(let item):
                Button("Move bottle to Trash", role: .destructive) { model.stop(item, delete: true) }
            case .unpin(let bottle, let item):
                Button("Remove shortcut", role: .destructive) { model.unpin(item, from: bottle.id) }
            }
            Button("Cancel", role: .cancel) { }
        } message: { _ in Text(confirmDetail) }
    }
    var confirmTitle: String {
        switch model.confirmation {
        case .stop(let item): return "Stop \(item.name)?"
        case .delete(let item): return "Move \(item.name) to the Trash?"
        case .unpin(_, let item): return "Remove \(item.name) from the library?"
        case nil: return ""
        }
    }
    var confirmDetail: String {
        switch model.confirmation {
        case .stop: return "This closes every Windows process in this bottle. Unsaved work will be lost."
        case .delete: return "StepUp will stop this bottle and move its Windows drive, installed apps and logs to the Trash. Unsaved work will be lost."
        case .unpin: return "The program and its files will stay where they are."
        case nil: return ""
        }
    }
}

struct WindowDragGestureArea: NSViewRepresentable {
    class DragArea: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
    func makeNSView(context: Context) -> NSView { DragArea() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct Sidebar: View {
    @EnvironmentObject var model: Workspace
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BrandMark()
                Text("StepUp").font(.system(size: 21, weight: .bold)).tracking(-0.7)
            }.padding(.leading, 10).padding(.top, 48).padding(.bottom, 28)
            row("All apps", "square.grid.2x2", .all, count: model.allApps.count)
            row("Activity", "waveform.path.ecg", .activity, count: model.live.isEmpty ? nil : model.live.count)
            HStack {
                Text("Bottles").font(.system(size: 12, weight: .semibold))
                Spacer()
                Button { model.sheet = .new } label: { Image(systemName: "plus").frame(width: 21, height: 21) }
                    .buttonStyle(.plain).help("New bottle").disabled(model.pendingCreation != nil)
            }.foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, 27).padding(.bottom, 6)
            ScrollView {
                VStack(spacing: 3) {
                    ForEach(model.bottles) { item in
                        row(item.name, "shippingbox.fill", .bottle(item.id), bottle: item)
                            .contextMenu { BottleActions(bottle: item) }
                    }
                    if model.bottles.isEmpty {
                        Text("No bottles yet").foregroundStyle(.secondary).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10)
                    }
                }
            }
            Divider().padding(.bottom, 12)
            Button { model.sheet = .runtime } label: {
                HStack(spacing: 11) {
                    Image(systemName: "gearshape").font(.system(size: 17)).frame(width: 22)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Settings").fontWeight(.medium)
                        HStack(spacing: 6) {
                            Circle().fill(model.engine == nil ? Color.orange : Color.green).frame(width: 6, height: 6)
                            Text(model.checking ? "Checking Wine" : model.engine.map { "Wine \($0.version)" } ?? "Wine unavailable")
                                .foregroundStyle(.secondary).font(.caption).lineLimit(1)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }.padding(10).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.bottom, 10)
        }.padding(.horizontal, 13)
            .background(scheme == .light ? Color(red: 0.961, green: 0.966, blue: 0.977) : Color(white: 0.135))
            .background(WindowDragGestureArea())
    }

    func row(_ title: String, _ symbol: String, _ location: Location, count: Int? = nil, bottle: Bottle? = nil) -> some View {
        let selected = model.location == location
        return Button { model.location = location } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                    .foregroundStyle(bottle?.tint ?? (selected ? .cobalt : .secondary))
                    .frame(width: 21)
                Text(title).font(.system(size: 14, weight: selected ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 2)
                if let count { Text("\(count)").font(.caption).foregroundStyle(.secondary) }
                if let bottle {
                    if model.busy[bottle.id] != nil { ProgressView().controlSize(.mini) }
                    else if model.isActive(bottle.id) { Circle().fill(.green).frame(width: 7, height: 7) }
                }
            }.padding(.horizontal, 11).frame(height: 37).contentShape(Rectangle())
                .background(selected ? Color.cobalt.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
    }
}

struct WelcomeView: View {
    @EnvironmentObject var model: Workspace
    var body: some View {
        VStack(spacing: 19) {
            BottleArtwork(tint: .cobalt).frame(height: 205)
                .overlay(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("StepUp").font(.system(size: 36, weight: .bold))
                        Text("Windows apps on your Mac").font(.title3)
                    }.foregroundStyle(.white).padding(30)
                }.clipShape(RoundedRectangle(cornerRadius: 18))
            if model.pendingCreation == nil {
                Text(model.engine == nil ? "Connect Wine" : "Create your first bottle").font(.title2.bold()).padding(.top, 30)
                Text(model.engine == nil ? "Choose a local Wine runtime in Settings." : "A bottle stores a Windows drive, apps and settings together.\nYou can create separate bottles for different apps.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Button(model.engine == nil ? "Settings" : "New bottle") { model.sheet = model.engine == nil ? .runtime : .new }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.checking)
            }
        }
    }
}
