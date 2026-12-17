import SwiftUI
import StepCore

struct BottleEditor: View {
    @EnvironmentObject var model: Workspace
    @Environment(\.dismiss) var dismiss
    let existing: Bottle?
    @State var bottle: Bottle
    @FocusState var focused: Bool
    init(existing: Bottle? = nil) {
        self.existing = existing
        _bottle = State(initialValue: existing ?? Bottle(name: ""))
    }
    var name: String { bottle.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var invalid: Bool { name.isEmpty || name.count > 80 || model.bottles.contains { $0.id != bottle.id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame } }
    var active: Bool { existing != nil && model.isActive(bottle.id) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "shippingbox.fill").foregroundStyle(bottle.tint.gradient).font(.system(size: 26))
                Text(existing == nil ? "New bottle" : "Bottle settings").font(.title2.bold())
            }
            if existing == nil {
                Text("Each bottle has a separate Windows drive and settings. Only run software you trust. Windows programs can access files on this Mac.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").fontWeight(.medium)
                TextField("e.g. Games", text: $bottle.name).textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
                if invalid && !name.isEmpty {
                    Text(name.count > 80 ? "Use at most 80 characters." : "A bottle already uses this name.").foregroundStyle(.orange).font(.caption)
                }
            }
            HStack(spacing: 13) {
                Text("Color")
                Spacer()
                ForEach(Color.swatches.indices, id: \.self) { i in
                    Button { bottle.color = i } label: {
                        Circle().fill(Color.swatches[i].gradient).frame(width: 23, height: 23)
                            .overlay { if bottle.color == i { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                    }.buttonStyle(.plain).accessibilityLabel(["Blue","Purple","Teal","Orange","Pink"][i])
                }
            }
            Divider()
            Picker("Windows profile", selection: $bottle.profile) {
                ForEach(Profile.allCases, id: \.self) { value in Text(value.title).tag(value) }
            }.disabled(active)
            Picker("Graphics", selection: $bottle.graphics) {
                ForEach(GraphicsBackend.allCases, id: \.self) { style in
                    Text(style.title).tag(style).disabled(model.engine?.supports(style) != true)
                }
            }.disabled(active)
            Toggle("Use Retina resolution", isOn: $bottle.retina).disabled(active)
            if active {
                Text("Stop this bottle to change its Windows profile, graphics or display.").font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Include Wine warnings in logs", isOn: $bottle.debug)
            if model.engine == nil {
                Button("Select a Wine runtime…") { model.sheet = .runtime }
            }
            Divider()
            HStack {
                if existing != nil {
                    Button("Show folder") { NSWorkspace.shared.open(model.library.folder(bottle.id)) }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(existing == nil ? "Create bottle" : "Save") {
                    bottle.name = name
                    dismiss()
                    if existing == nil { model.create(bottle) }
                    else { model.configure(bottle) }
                }.keyboardShortcut(.defaultAction).disabled(invalid || model.engine == nil || (existing == nil && model.pendingCreation != nil))
            }
        }.padding(26).frame(width: 440)
            .onAppear { focused = existing == nil }
    }
}

struct ShortcutEditor: View {
    @EnvironmentObject var model: Workspace
    @Environment(\.dismiss) var dismiss
    @State var bottleID: UUID
    @State var item: Shortcut
    let mode: Intent
    @State var pin = false
    @State private var fixedURL: URL?
    var target: URL { fixedURL ?? item.url(in: model.library.drive(bottleID)) }
    var action: String {
        switch mode {
        case .edit: return "Save"
        case .install: return "Install"
        case .pin: return "Add shortcut"
        case .run: return "Run"
        }
    }
    var valid: Bool {
        !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (try? Arguments.parse(item.options)) != nil && model.busy[bottleID] == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 13) {
                AppGlyph(kind: item.glyph, size: 38)
                Text(mode.rawValue).font(.title2.bold())
            }
            Picker("Bottle", selection: $bottleID) {
                ForEach(model.bottles) { bottle in Text(bottle.name).tag(bottle.id) }
            }.disabled(mode == .edit)
            VStack(alignment: .leading, spacing: 7) {
                Text("Windows file").fontWeight(.medium)
                HStack {
                    Text(target.path).lineLimit(2).truncationMode(.middle).foregroundStyle(.secondary)
                        .textSelection(.enabled).help(target.path)
                    Spacer()
                    Button("Browse…") {
                        if let file = model.chooseFile(in: target.deletingLastPathComponent(), installer: mode == .install) {
                            fixedURL = file
                            let next = Shortcut.file(file, drive: model.library.drive(bottleID))
                            item.path = next.path
                            item.glyph = next.glyph
                            if mode != .edit { item.name = next.name }
                        }
                    }
                }
            }
            if mode == .run {
                Toggle("Save as a shortcut", isOn: $pin)
            }
            if pin || mode == .edit || mode == .pin {
                TextField("Shortcut name", text: $item.name).textFieldStyle(.roundedBorder).controlSize(.large)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Arguments").fontWeight(.medium)
                TextField("Optional", text: $item.options).textFieldStyle(.roundedBorder).controlSize(.large)
                if (try? Arguments.parse(item.options)) == nil {
                    Text("Close the quotation mark.").foregroundStyle(.orange).font(.caption)
                }
            }
            if mode == .install {
                Text("After setup, StepUp checks the Windows desktop and Start Menu for shortcuts. You can also add the installed EXE manually.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if mode == .run || mode == .install {
                Label("Only run files you trust. Windows apps can access your Mac files.", systemImage: "exclamationmark.shield")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(action) {
                    var saved = item
                    saved.path = Shortcut.file(target, drive: model.library.drive(bottleID)).path
                    if mode == .run && pin && model.bottles.contains(where: { $0.apps.contains(where: { $0.id == item.id }) }) {
                        saved = Shortcut(item.name, saved.path, options: item.options, glyph: item.glyph)
                    }
                    if pin || mode == .edit || mode == .pin { model.pin(saved, to: bottleID) }
                    dismiss()
                    if mode == .run || mode == .install {
                        model.location = .bottle(bottleID)
                        model.launch(saved, in: bottleID, installing: mode == .install)
                    }
                }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }
        .frame(width: 424).padding(26)
        .onAppear { fixedURL = target }
    }
}

struct RuntimeView: View {
    @EnvironmentObject var model: Workspace
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                BrandMark()
                Text("StepUp settings").font(.title2.bold())
                Spacer()
                Text("v0.1.0").foregroundStyle(.secondary)
            }
            Divider()
            Text("Wine runtime").font(.headline)
            if model.checking {
                ProgressView().controlSize(.small)
            } else if let runtime = model.engine {
                Label("Wine \(runtime.version)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Text(runtime.wine.path).textSelection(.enabled).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let message = model.runtimeProblem {
                Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text("Choose a trusted wine or wine64 executable. StepUp runs it to check its version. Switching Wine can update existing bottles the next time they start.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Detect automatically") { model.detect(custom: nil) }
                Button("Choose executable…") {
                    let panel = NSOpenPanel()
                    panel.prompt = "Use Wine"
                    panel.directoryURL = model.engine?.wine.deletingLastPathComponent()
                    if panel.runModal() == .OK, let file = panel.url { model.detect(custom: file.path) }
                }
            }.disabled(model.checking || model.working || !model.running.isEmpty)
            if model.working || !model.running.isEmpty {
                Text("Stop active bottles before changing runtimes.").foregroundStyle(.secondary).font(.callout)
            }
            Divider()
            HStack {
                Button("Show bottles in Finder") { NSWorkspace.shared.open(model.library.bottles) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 470)
    }
}
