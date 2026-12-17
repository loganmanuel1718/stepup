import SwiftUI
import StepCore

struct BottleActions: View {
    @EnvironmentObject var model: Workspace
    let bottle: Bottle
    var body: some View {
        Button("Bottle settings…", systemImage: "slider.horizontal.3") { model.sheet = .settings(bottle) }
        Button("Find installed shortcuts", systemImage: "arrow.clockwise") { model.refresh(bottle.id) }
        Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.open(model.library.folder(bottle.id)) }
        Divider()
        Button("Duplicate bottle", systemImage: "plus.square.on.square") { model.duplicate(bottle) }
            .disabled(model.isActive(bottle.id))
        Button("Stop bottle…", systemImage: "stop.circle") { model.confirmation = .stop(bottle) }
            .disabled(!model.isActive(bottle.id))
        Divider()
        Button("Move to Trash…", systemImage: "trash", role: .destructive) { model.confirmation = .delete(bottle) }
    }
}

struct BottleView: View {
    @EnvironmentObject var model: Workspace
    let bottle: Bottle
    @AppStorage("listMode") private var listMode = false
    var visible: [Shortcut] {
        bottle.apps.filter { model.search.isEmpty || $0.name.localizedCaseInsensitiveContains(model.search) }
    }
    var state: String {
        if let busy = model.busy[bottle.id] { return busy }
        if model.checking { return "Checking" }
        if model.engine == nil { return "Wine unavailable" }
        return model.isActive(bottle.id) ? "Running" : "Ready"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ZStack(alignment: .leading) {
                BottleArtwork(tint: bottle.tint)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 7) {
                        Circle().fill(model.isActive(bottle.id) ? Color.mint : Color.white.opacity(0.8)).frame(width: 7, height: 7)
                        Text(state).fontWeight(.semibold)
                        Text("·").opacity(0.7)
                        Text(bottle.profile.title)
                        Text("·").opacity(0.7)
                        Text("64-bit")
                        if bottle.graphics != .wine {
                            Text("·").opacity(0.7)
                            Text(bottle.graphics.rawValue.uppercased())
                        }
                    }.font(.system(size: 13)).foregroundStyle(.white.opacity(0.92))
                    Text(bottle.name).font(.system(size: 36, weight: .bold)).tracking(-0.9)
                        .lineLimit(1).foregroundStyle(.white).padding(.top, 6)
                    Spacer()
                    HStack(spacing: 9) {
                        Button { model.pick(.install) } label: {
                            Label("Install app", systemImage: "arrow.down.to.line")
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 16).frame(height: 36)
                                .foregroundStyle(Color(white: 0.13)).background(.white, in: RoundedRectangle(cornerRadius: 9))
                        }.keyboardShortcut("i").help("Choose an EXE or MSI installer")
                        Button { model.pick(.run) } label: {
                            Label("Run file", systemImage: "play.fill")
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 15).frame(height: 36)
                                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
                        }.help("Run a Windows file with optional arguments")
                        if model.isActive(bottle.id) {
                            Button { model.confirmation = .stop(bottle) } label: {
                                Image(systemName: "stop.fill").font(.system(size: 12)).foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
                            }.help("Stop this bottle")
                        }
                    }.buttonStyle(.plain)
                }.padding(.vertical, 25).padding(.leading, 26).padding(.trailing, 240)
            }
            .frame(height: 180)
            .overlay(alignment: .topTrailing) {
                Menu { BottleActions(bottle: bottle) } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 31, height: 31).background(.white.opacity(0.19), in: Circle())
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).tint(.white).fixedSize()
                    .help("Bottle settings and actions").padding(15)
            }
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 9) {
                    Text("Apps").font(.system(size: 20, weight: .bold))
                    Text("\(bottle.apps.count)").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.primary.opacity(0.06), in: Capsule())
                    Spacer()
                    Button { model.pick(.pin) } label: { Label("Add shortcut", systemImage: "plus") }.buttonStyle(QuietButton())
                    Picker("View", selection: $listMode) {
                        Image(systemName: "square.grid.2x2").tag(false)
                        Image(systemName: "list.bullet").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 72)
                }
                if visible.isEmpty {
                    Text(model.search.isEmpty ? "Add a shortcut or install a Windows app to get started." : "No apps match this search.")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(28)
                } else {
                    LazyVGrid(columns: listMode ? [GridItem(.flexible())] :
                                Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                        ForEach(visible) { app in
                            ShortcutTile(bottle: bottle, app: app, list: listMode)
                        }
                    }
                }
            }
            if model.search.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Bottle tools").font(.system(size: 20, weight: .bold))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 11) {
                        tool("Open C: drive", "folder", .blue) { NSWorkspace.shared.open(model.library.drive(bottle.id)) }
                        tool("Wine settings", "gearshape", .indigo, path: "system32/winecfg.exe")
                        tool("Uninstaller", "trash", .orange, path: "system32/uninstaller.exe")
                        tool("Task Manager", "chart.bar.xaxis", .teal, path: "system32/taskmgr.exe")
                        tool("Registry Editor", "square.grid.3x3.topleft.filled", .purple, path: "regedit.exe")
                        tool("Bottle settings", "slider.horizontal.3", .blue) { model.sheet = .settings(bottle) }
                    }
                }
            }
        }
        .disabled(model.busy[bottle.id] != nil)
    }

    func tool(_ name: String, _ symbol: String, _ color: Color, path: String = "", action: (() -> Void)? = nil) -> some View {
        Button {
            if let action { action() }
            else { model.launch(Shortcut(name, "windows/" + path), in: bottle.id) }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: symbol).foregroundStyle(color)
                    .font(.system(size: 16, weight: .medium)).frame(width: 31, height: 31)
                    .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
                Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .medium)).foregroundStyle(.tertiary)
            }.padding(.horizontal, 13).frame(height: 58).contentShape(Rectangle())
        }.buttonStyle(.plain).modifier(BorderCard())
    }
}

struct ShortcutTile: View {
    @EnvironmentObject var model: Workspace
    let bottle: Bottle
    let app: Shortcut
    var list = false
    var showBottle = false
    var path: URL { app.url(in: model.library.drive(bottle.id)) }
    var body: some View {
        ZStack(alignment: list ? .trailing : .topTrailing) {
            Button { model.launch(app, in: bottle.id) } label: {
                if list {
                    HStack(spacing: 14) {
                        AppGlyph(kind: app.glyph, size: 32)
                        Text(app.name).fontWeight(.medium).lineLimit(1)
                        Spacer()
                        if showBottle { Label(bottle.name, systemImage: "shippingbox.fill").foregroundStyle(bottle.tint) }
                        Text(app.lastOpened.map { $0.formatted(.relative(presentation: .named)) } ?? "Never opened")
                            .font(.caption).foregroundStyle(.secondary)
                    }.padding(.leading, 14).padding(.trailing, 48).frame(height: 56).contentShape(Rectangle())
                } else {
                    VStack(spacing: 14) {
                        AppGlyph(kind: app.glyph)
                        Text(app.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    }.padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: 132).contentShape(Rectangle())
                }
            }.buttonStyle(.plain).help("Open \(app.name)")
            Menu { actions } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 25, height: 25).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(6)
                .help("Options for \(app.name)")
        }.modifier(BorderCard()).contextMenu { actions }
            .disabled(model.busy[bottle.id] != nil)
    }
    @ViewBuilder var actions: some View {
        Button("Open", systemImage: "play") { model.launch(app, in: bottle.id) }
        Button("Run with options…", systemImage: "terminal") { model.sheet = .shortcut(bottle.id, app, .run) }
        Button("Edit shortcut…", systemImage: "pencil") { model.sheet = .shortcut(bottle.id, app, .edit) }
        Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([path]) }
        Divider()
        Button("Remove shortcut…", systemImage: "minus.circle", role: .destructive) {
            model.confirmation = .unpin(bottle, app)
        }
    }
}

struct AllAppsView: View {
    @EnvironmentObject var model: Workspace
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("All apps").font(.largeTitle.bold())
                Spacer()
                Button { model.pick(.run) } label: { Label("Run file", systemImage: "play.fill") }.buttonStyle(QuietButton())
            }
            let matches = model.allApps.filter { bottle, item in
                model.search.isEmpty || item.name.localizedCaseInsensitiveContains(model.search) ||
                    bottle.name.localizedCaseInsensitiveContains(model.search)
            }.sorted { ($0.1.lastOpened ?? .distantPast) > ($1.1.lastOpened ?? .distantPast) }
            ForEach(matches.indices, id: \.self) { i in
                ShortcutTile(bottle: matches[i].0, app: matches[i].1, list: true, showBottle: true)
            }
            if matches.isEmpty { Text("No apps found.").foregroundStyle(.secondary) }
        }
    }
}
