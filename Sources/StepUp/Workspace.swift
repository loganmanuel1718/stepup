import SwiftUI
import UniformTypeIdentifiers
import StepCore

enum Location: Hashable {
    case all, activity, bottle(UUID)
}

enum Intent: String {
    case run = "Run file", install = "Install app", pin = "Add shortcut", edit = "Edit shortcut"
}
enum Panel: Identifiable {
    case new, settings(Bottle), shortcut(UUID, Shortcut, Intent), runtime, log(Session)
    var id: String { String(describing: self) }
}
enum Confirmation: Identifiable {
    case stop(Bottle), delete(Bottle), unpin(Bottle, Shortcut)
    var id: String { String(describing: self) }
}

@MainActor
final class Workspace: ObservableObject {
    let library = Library()
    @Published var bottles: [Bottle] = []
    @Published var engine: Engine?
    @Published var location: Location = .all {
        didSet {
            search = ""
            if case .bottle(let id) = location { selectedID = id }
        }
    }
    @Published var sheet: Panel?
    @Published var confirmation: Confirmation?
    @Published var problem: String?
    @Published var runtimeProblem: String?
    @Published var search = ""
    @Published var selectedID: UUID? {
        didSet { UserDefaults.standard.set(selectedID?.uuidString, forKey: "selected") }
    }
    @Published var checking = true
    @Published var busy: [UUID: String] = [:]
    @Published var activity: [Session] = []
    @Published var running = Set<UUID>()
    @Published var live = Set<UUID>()
    @Published var pendingURL: URL?
    @Published var pendingCreation: Bottle?
    private var started = false
    private var timer: Timer?
    private var probing = false
    var current: Bottle? { bottles.first { $0.id == selectedID } ?? bottles.first }
    var allApps: [(Bottle, Shortcut)] { bottles.flatMap { b in b.apps.map { (b, $0) } } }
    var working: Bool { !busy.isEmpty || !live.isEmpty }

    func start() {
        guard !started else { return }
        started = true
        do {
            let items = try library.load()
            bottles = items
            let saved = UserDefaults.standard.string(forKey: "selected")
            if let item = items.first(where: { $0.id.uuidString == saved }) ?? items.first {
                location = .bottle(item.id)
            }
            activity = items.flatMap { library.history($0.id) }.sorted { $0.date > $1.date }
        } catch { problem = error.localizedDescription }
        detect(custom: UserDefaults.standard.string(forKey: "wine")) {
            if self.bottles.isEmpty, CommandLine.arguments.contains("--starter"), self.problem == nil {
                self.create(Bottle(name: "Personal"))
            } else if let url = self.pendingURL, self.current != nil {
                self.openFile(url)
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 7, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.working || !self.running.isEmpty else { return }
                self.probe()
            }
        }
    }

    private func background<T>(_ work: @escaping () throws -> T,
                               done: @escaping (Result<T, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try work() }
            DispatchQueue.main.async { done(result) }
        }
    }

    func detect(custom: String?, completion: (() -> Void)? = nil) {
        checking = true
        background({ try Engine.detect(custom: custom) }) { result in
            self.checking = false
            switch result {
            case .success(let engine):
                UserDefaults.standard.set(custom, forKey: "wine")
                self.engine = engine
                self.runtimeProblem = nil
                self.probe()
                completion?()
            case .failure(let error):
                self.runtimeProblem = error.localizedDescription
            }
        }
    }

    func probe() {
        guard !probing, let runtime = engine, !bottles.isEmpty else { return }
        let ids = bottles.map(\.id)
        let library = library
        probing = true
        background({
            Set(ids.filter { (try? runtime.running(library.prefix($0))) == true })
        }) { result in
            self.probing = false
            if let ids = try? result.get() { self.running = ids }
        }
    }

    func isActive(_ id: UUID) -> Bool {
        running.contains(id) || activity.contains { live.contains($0.id) && $0.bottle == id }
    }

    func save(_ item: Bottle) {
        do {
            try library.save(item)
            if let index = bottles.firstIndex(where: { $0.id == item.id }) { bottles[index] = item }
            else { bottles.append(item) }
        } catch { problem = error.localizedDescription }
    }

    func pin(_ item: Shortcut, to id: UUID) {
        guard var bottle = bottles.first(where: { $0.id == id }) else { return }
        if let i = bottle.apps.firstIndex(where: { $0.id == item.id }) { bottle.apps[i] = item }
        else if !bottle.apps.contains(where: { $0.path == item.path && $0.options == item.options }) {
            bottle.apps.append(item)
        }
        save(bottle)
    }

    func unpin(_ item: Shortcut, from id: UUID) {
        guard var bottle = bottles.first(where: { $0.id == id }) else { return }
        bottle.apps.removeAll { $0.id == item.id }
        save(bottle)
    }

    private func begin(_ title: String, bottle: Bottle) -> Session {
        let entry = Session(title, in: bottle.id)
        live.insert(entry.id)
        activity.insert(entry, at: 0)
        return entry
    }

    private func finish(_ input: Session, status: Int32, error: Error? = nil) {
        var entry = input
        entry.status = status
        entry.end = Date()
        entry.detail = error?.localizedDescription
        live.remove(entry.id)
        if let i = activity.firstIndex(where: { $0.id == entry.id }) { activity[i] = entry }
        try? library.record(entry)
        if let error { problem = error.localizedDescription }
        else if status != 0 && status != 3010 && busy[entry.bottle] != "Stopping" {
            problem = "\(entry.title) exited with code \(status). Open Activity for the launch log."
        }
        probe()
    }

    func create(_ bottle: Bottle) {
        guard let runtime = engine else { sheet = .runtime; return }
        guard pendingCreation == nil else { return }
        do { try library.reserve(bottle) } catch { problem = error.localizedDescription; return }
        pendingCreation = bottle
        busy[bottle.id] = "Creating"
        let entry = begin("Create \(bottle.name)", bottle: bottle)
        let library = library
        background({
            let log = try library.openLog(entry)
            defer { try? log.close() }
            return try runtime.create(bottle, library: library, log: log)
        }) { result in
            self.pendingCreation = nil
            self.busy[bottle.id] = nil
            switch result {
            case .success(let item):
                self.bottles.append(item)
                self.location = .bottle(item.id)
                self.finish(entry, status: 0)
                if let url = self.pendingURL { self.openFile(url) }
            case .failure(let error):
                self.finish(entry, status: -1, error: error)
                DispatchQueue.global(qos: .utility).async {
                    try? runtime.stop(library.prefix(bottle.id))
                    try? library.trash(bottle.id)
                }
            }
        }
    }

    func configure(_ item: Bottle) {
        guard let previous = bottles.first(where: { $0.id == item.id }) else { return }
        let settingsChanged = previous.retina != item.retina || previous.profile != item.profile
        let graphicsChanged = previous.graphics != item.graphics
        guard settingsChanged || graphicsChanged else { save(item); return }
        guard let runtime = engine else { sheet = .runtime; return }
        busy[item.id] = "Applying settings"
        let library = library
        let entry = begin("Configure \(item.name)", bottle: item)
        background({
            let log = try library.openLog(entry)
            defer { try? log.close() }
            guard try !runtime.running(library.prefix(item.id)) else {
                throw StepError("Stop the bottle before changing Windows or display settings.")
            }
            if graphicsChanged { try runtime.setGraphics(item, library: library) }
            do {
                if settingsChanged { try runtime.configure(item, library: library, log: log, boot: false) }
            } catch {
                if graphicsChanged { try? runtime.setGraphics(previous, library: library) }
                throw error
            }
        }) { result in
            self.busy[item.id] = nil
            switch result {
            case .success:
                self.save(item)
                self.finish(entry, status: 0)
            case .failure(let error): self.finish(entry, status: -1, error: error)
            }
        }
    }

    func duplicate(_ source: Bottle) {
        guard let runtime = engine else { sheet = .runtime; return }
        let library = library
        busy[source.id] = "Duplicating"
        var name = source.name + " copy"
        var index = 2
        while bottles.contains(where: { $0.name == name }) {
            name = "\(source.name) copy \(index)"
            index += 1
        }
        background({
            try runtime.duplicate(source, named: name, library: library)
        }) { result in
            self.busy[source.id] = nil
            switch result {
            case .success(let item):
                self.bottles.append(item)
                self.location = .bottle(item.id)
            case .failure(let error): self.problem = error.localizedDescription
            }
        }
    }

    func stop(_ item: Bottle, delete: Bool = false) {
        guard let runtime = engine else { sheet = .runtime; return }
        let library = library
        busy[item.id] = "Stopping"
        background({
            try runtime.stop(library.prefix(item.id))
            if delete { try library.trash(item.id) }
        }) { result in
            self.busy[item.id] = nil
            switch result {
            case .success:
                self.running.remove(item.id)
                if delete {
                    self.bottles.removeAll { $0.id == item.id }
                    self.activity.removeAll { $0.bottle == item.id }
                    self.location = self.bottles.first.map { .bottle($0.id) } ?? .all
                }
            case .failure(let error): self.problem = error.localizedDescription
            }
        }
    }

    func refresh(_ id: UUID) {
        let library = library
        background({ library.discover(id) }) { result in
            guard let items = try? result.get(), var bottle = self.bottles.first(where: { $0.id == id }),
                  self.busy[id] == nil else { return }
            let newItems = items.filter { app in !bottle.apps.contains { $0.path == app.path } }
            if !newItems.isEmpty { bottle.apps.append(contentsOf: newItems); self.save(bottle) }
        }
    }

    func launch(_ app: Shortcut, in id: UUID, installing: Bool = false) {
        guard let runtime = engine else { sheet = .runtime; return }
        guard var bottle = bottles.first(where: { $0.id == id }), busy[id] == nil else { return }
        if let index = bottle.apps.firstIndex(where: { $0.id == app.id }) {
            bottle.apps[index].lastOpened = .now
            save(bottle)
        }
        let prefix = installing ? "Install " : app.glyph == .link ? "Open shortcut · " : ""
        let entry = begin(prefix + app.name, bottle: bottle)
        let library = library
        background({
            let log = try library.openLog(entry)
            defer { try? log.close() }
            return try runtime.launch(app, in: bottle, library: library, log: log)
        }) { result in
            guard self.bottles.contains(where: { $0.id == id }) else { self.live.remove(entry.id); return }
            switch result {
            case .success(let code):
                self.finish(entry, status: code)
                if installing {
                    self.refresh(id)
                    // A bootstrapper can return while its child is still installing.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                        self.refresh(id)
                    }
                }
            case .failure(let error): self.finish(entry, status: -1, error: error)
            }
        }
    }

    func pick(_ intent: Intent) {
        guard let item = current else { sheet = .new; return }
        if let url = chooseFile(in: intent == .pin ? library.drive(item.id) : nil, installer: intent == .install) {
            openFile(url, intent: intent)
        }
    }

    func openFile(_ url: URL, intent: Intent = .run) {
        guard url.isFileURL, ["exe", "msi", "lnk"].contains(url.pathExtension.lowercased()) else {
            problem = "Choose a Windows EXE, MSI or LNK file."
            return
        }
        guard let bottle = current, !checking else {
            pendingURL = url
            if !checking && pendingCreation == nil { sheet = engine == nil ? .runtime : .new }
            return
        }
        pendingURL = nil
        let item = Shortcut.file(url, drive: library.drive(bottle.id))
        let mode = item.glyph == .installer && intent == .run ? Intent.install : intent
        sheet = .shortcut(bottle.id, item, mode)
    }

    func chooseFile(in folder: URL?, installer: Bool = false) -> URL? {
        let panel = NSOpenPanel()
        panel.directoryURL = folder
        panel.allowedContentTypes = (installer ? ["exe","msi"] : ["exe","msi","lnk"]).compactMap { UTType(filenameExtension: $0) }
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url : nil
    }
}
