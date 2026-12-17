import Foundation

public struct Library: Sendable {
    public let root: URL
    private var fm: FileManager { .default }
    public init(root: URL = URL.applicationSupportDirectory.appending(path: "StepUp", directoryHint: .isDirectory)) {
        self.root = root
    }

    public var bottles: URL { root.appendingPathComponent("Bottles", isDirectory: true) }
    public func folder(_ id: UUID) -> URL { bottles.appendingPathComponent(id.uuidString, isDirectory: true) }
    public func prefix(_ id: UUID) -> URL { folder(id).appendingPathComponent("prefix", isDirectory: true) }
    public func drive(_ id: UUID) -> URL { prefix(id).appendingPathComponent("drive_c", isDirectory: true) }
    public func logs(_ id: UUID) -> URL { folder(id).appendingPathComponent("Activity", isDirectory: true) }
    public func output(_ session: Session) -> URL { logs(session.bottle).appendingPathComponent(session.id.uuidString + ".log") }

    private func realDirectory(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    public func load() throws -> [Bottle] {
        try fm.createDirectory(at: bottles, withIntermediateDirectories: true)
        var loaded = [Bottle]()
        for url in try fm.contentsOfDirectory(at: bottles, includingPropertiesForKeys: nil) {
            guard let id = UUID(uuidString: url.lastPathComponent), realDirectory(url) else { continue }
            let file = url.appendingPathComponent("bottle.json")
            guard fm.fileExists(atPath: file.path) else { continue }
            let item = try JSONDecoder().decode(Bottle.self, from: Data(contentsOf: file))
            guard item.id == id else { throw StepError("Bottle metadata does not match \(url.path).") }
            loaded.append(item)
        }
        return loaded.sorted { $0.created < $1.created }
    }

    public func reserve(_ bottle: Bottle) throws {
        try fm.createDirectory(at: bottles, withIntermediateDirectories: true)
        try fm.createDirectory(at: folder(bottle.id), withIntermediateDirectories: false)
        try fm.createDirectory(at: logs(bottle.id), withIntermediateDirectories: false)
    }

    public func verify(_ id: UUID) throws {
        guard realDirectory(folder(id)), realDirectory(prefix(id)), realDirectory(drive(id)),
              fm.fileExists(atPath: prefix(id).appendingPathComponent("system.reg").path) else {
            throw StepError("The Windows files are missing or incomplete. Check \(prefix(id).path) in Finder.")
        }
    }

    public func save(_ bottle: Bottle) throws {
        let file = folder(bottle.id).appendingPathComponent("bottle.json")
        try JSONEncoder().encode(bottle).write(to: file, options: .atomic)
    }

    public func trash(_ id: UUID) throws {
        guard realDirectory(folder(id)) else { throw StepError("The bottle folder was moved.") }
        try fm.trashItem(at: folder(id), resultingItemURL: nil)
    }

    public func record(_ session: Session) throws {
        let file = logs(session.bottle).appendingPathComponent(session.id.uuidString + ".json")
        try JSONEncoder().encode(session).write(to: file, options: .atomic)
    }

    public func history(_ id: UUID) -> [Session] {
        let files = (try? fm.contentsOfDirectory(at: logs(id), includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { url -> Session? in
            guard url.pathExtension == "json", let data = try? Data(contentsOf: url),
                  let entry = try? JSONDecoder().decode(Session.self, from: data),
                  entry.bottle == id else { return nil }
            return entry
        }.sorted { $0.date > $1.date }
    }

    public func tail(_ session: Session, bytes: UInt64 = 65536) -> String {
        guard let file = try? FileHandle(forReadingFrom: output(session)) else { return "" }
        defer { try? file.close() }
        let size = (try? file.seekToEnd()) ?? 0
        try? file.seek(toOffset: size > bytes ? size - bytes : 0)
        let data = (try? file.read(upToCount: Int(bytes))) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// Only enumerate Windows' menu and desktop locations. Wine can link a
    /// user's Documents and other folders back to the Mac.
    public func discover(_ id: UUID) -> [Shortcut] {
        let disk = drive(id)
        guard realDirectory(disk) else { return [] }
        let users = disk.appendingPathComponent("users")
        let profiles = realDirectory(users) ? (try? fm.contentsOfDirectory(at: users, includingPropertiesForKeys: nil)) ?? [] : []
        let roots = ["ProgramData/Microsoft/Windows/Start Menu/Programs"]
            + profiles.filter(realDirectory).flatMap { user in
                ["users/\(user.lastPathComponent)/Desktop",
                 "users/\(user.lastPathComponent)/AppData/Roaming/Microsoft/Windows/Start Menu/Programs"]
            }
        var seen = Set<String>()
        var apps = [Shortcut]()
        for path in roots {
            let root = disk.appendingPathComponent(path)
            guard realDirectory(root),
                  root.resolvingSymlinksInPath().path.hasPrefix(disk.resolvingSymlinksInPath().path + "/"),
                  let files = fm.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey],
                                            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in files {
                guard url.pathExtension.lowercased() == "lnk",
                      (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == false else { continue }
                let item = Shortcut.file(url, drive: disk)
                guard !item.name.lowercased().hasPrefix("uninstall"),
                      seen.insert(item.name.lowercased()).inserted else { continue }
                apps.append(item)
            }
        }
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
