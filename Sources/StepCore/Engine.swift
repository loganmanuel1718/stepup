import Foundation

public struct Engine: Equatable, Sendable {
    public let wine: URL
    public let server: URL
    public let version: String

    public static var candidates: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let dirs = [
            "\(home)/Library/Application Support/com.franke.Whisky/Libraries/Wine/bin",
            "\(home)/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/Wine/bin",
            "/Applications/Wine Stable.app/Contents/Resources/wine/bin",
            "/Applications/Wine Devel.app/Contents/Resources/wine/bin",
            "/Applications/Wine Staging.app/Contents/Resources/wine/bin",
            "/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin"
        ]
        return dirs.flatMap { dir in ["wine64", "wine"].map { URL(fileURLWithPath: "\(dir)/\($0)") } }
    }

    public static func detect(custom: String? = nil) throws -> Engine {
        if let custom, !custom.isEmpty { return try Engine(URL(fileURLWithPath: custom)) }
        var failure: Error?
        for file in candidates where FileManager.default.isExecutableFile(atPath: file.path) {
            do { return try Engine(file) } catch { failure = error }
        }
        throw failure ?? StepError("Select a Wine executable to run Windows apps. StepUp looks for Wine and Whisky libraries automatically.")
    }

    public init(_ file: URL) throws {
        let sibling = file.deletingLastPathComponent().appendingPathComponent("wineserver")
        guard ["wine", "wine64"].contains(file.lastPathComponent),
              FileManager.default.isExecutableFile(atPath: file.path),
              FileManager.default.isExecutableFile(atPath: sibling.path) else {
            throw StepError("Choose wine or wine64 from a trusted installation with wineserver in the same bin folder.")
        }
        let output = Pipe()
        let code = try Self.process(file, ["--version"], environment: Self.base(file),
                                    log: output.fileHandleForWriting, timeout: 10)
        try output.fileHandleForWriting.close()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard code == 0, text.lowercased().hasPrefix("wine-") else {
            throw StepError("Wine could not start. Check this installation and Rosetta.\n\(text.prefix(220))")
        }
        wine = file
        server = sibling
        version = String(text.dropFirst(5))
    }

    private static func base(_ file: URL) -> [String: String] {
        let keep = ["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "LC_CTYPE", "DISPLAY", "TZ"]
        var env = ProcessInfo.processInfo.environment.filter { keep.contains($0.key) }
        env["PATH"] = file.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin"
        env["MVK_CONFIG_LOG_LEVEL"] = "1"
        return env
    }

    public func environment(_ prefix: URL, debug: Bool = false, graphics: GraphicsBackend = .wine, initializing: Bool = false) -> [String:String] {
        var env = Self.base(wine)
        env["WINEPREFIX"] = prefix.path
        env["WINESERVER"] = server.path
        env["WINEDEBUG"] = debug ? "warn+all" : "-all,err+all"
        env["WINEDLLOVERRIDES"] = "winemenubuilder.exe=d" + (initializing ? ";mscoree,mshtml=" : "")
            + (graphics != .wine ? ";d3d11,d3d10core,dxgi=n,b" : "")
        if graphics == .dxvk {
            env["DXVK_ASYNC"] = "1"
            env["STEAM_RUNTIME"] = "0"
        }
        return env
    }

    /// Call on a background queue. No shell, no global process-name operations.
    private static func process(_ file: URL, _ args: [String], environment: [String:String],
                                directory: URL? = nil, log: FileHandle = .nullDevice,
                                timeout: TimeInterval? = nil) throws -> Int32 {
        let task = Process()
        task.executableURL = file
        task.arguments = args
        task.environment = environment
        task.currentDirectoryURL = directory ?? FileManager.default.homeDirectoryForCurrentUser
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = log
        task.standardError = log
        let done = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in done.signal() }
        try task.run()
        if let timeout {
            if done.wait(timeout: .now() + timeout) == .timedOut {
                if task.isRunning { task.terminate() }
                throw StepError("\(file.lastPathComponent) timed out. Check the activity log.")
            }
        } else { done.wait() }
        return task.terminationStatus
    }

    public func running(_ prefix: URL) throws -> Bool {
        let code = try Self.process(server, ["-k0"], environment: environment(prefix), timeout: 5)
        guard code == 0 || code == 1 else { throw StepError("Could not query the Wine server.") }
        return code == 0
    }

    public func stop(_ prefix: URL) throws {
        if try running(prefix) {
            let env = environment(prefix)
            guard try Self.process(server, ["-k"], environment: env, timeout: 12) == 0,
                  try Self.process(server, ["-w"], environment: env, timeout: 20) == 0 else {
                throw StepError("Could not stop this bottle. Close its Windows apps and try again.")
            }
        }
    }

    public static func launchArguments(file: URL, options: String) throws -> [String] {
        let extra = try Arguments.parse(options)
        let path = "Z:" + file.path.replacingOccurrences(of: "/", with: "\\")
        switch file.pathExtension.lowercased() {
        case "exe": return [file.path] + extra
        case "msi": return ["msiexec.exe", "/i", path] + extra
        // The shortcut handler can detach. /wait can report a spurious error
        // after a successful handoff. Track the bottle separately via wineserver.
        case "lnk": return ["start.exe", "/unix", file.path] + extra
        default: throw StepError("Choose a Windows EXE, MSI or LNK file.")
        }
    }

    public func launch(_ item: Shortcut, in bottle: Bottle, library: Library, log: FileHandle) throws -> Int32 {
        try library.verify(bottle.id)
        try checkGraphics(bottle, library: library)
        let file = item.url(in: library.drive(bottle.id))
        guard FileManager.default.isReadableFile(atPath: file.path) else {
            throw StepError("Couldn’t find \(file.lastPathComponent). Edit the shortcut to choose its new location.")
        }
        return try Self.process(wine, Self.launchArguments(file: file, options: item.options),
                                environment: environment(library.prefix(bottle.id), debug: bottle.debug, graphics: bottle.graphics),
                                directory: file.deletingLastPathComponent(), log: log)
    }

    public func configure(_ bottle: Bottle, library: Library, log: FileHandle, boot: Bool) throws {
        let prefix = library.prefix(bottle.id)
        let env = environment(prefix, initializing: boot)
        func run(_ args: [String]) throws {
            let code = try Self.process(wine, args, environment: env, log: log, timeout: 180)
            guard code == 0 else { throw StepError("\(args[0]) exited with code \(code). See the activity log.") }
        }
        if boot {
            try FileManager.default.createDirectory(at: prefix, withIntermediateDirectories: false)
            // A first Wine command initializes an empty prefix. Avoid a second concurrent wineboot.
            try run(["cmd.exe", "/d", "/c", "ver"])
        } else {
            try library.verify(bottle.id)
        }
        try run(["winecfg", "-v", bottle.profile.rawValue])
        try run(["reg.exe", "add", "HKCU\\Software\\Wine\\Mac Driver", "/v", "RetinaMode",
                 "/t", "REG_SZ", "/d", bottle.retina ? "Y" : "N", "/f"])
        // Wine may flush the registry only as the server exits.
        guard try Self.process(server, ["-w"], environment: env, timeout: 60) == 0 else {
            throw StepError("Wine could not finish writing the configuration.")
        }
        try library.verify(bottle.id)
    }

    public func create(_ input: Bottle, library: Library, log: FileHandle) throws -> Bottle {
        var result = input
        try configure(input, library: library, log: log, boot: true)
        if input.graphics != .wine { try setGraphics(input, library: library) }
        result.apps = Shortcut.defaults(in: library.drive(input.id))
        try library.save(result)
        return result
    }

    public func duplicate(_ original: Bottle, named name: String, library: Library) throws -> Bottle {
        try library.verify(original.id)
        let prefix = library.prefix(original.id)
        guard try !running(prefix) else { throw StepError("Stop this bottle before duplicating it.") }
        var clone = Bottle(name: name, profile: original.profile, color: original.color)
        clone.retina = original.retina
        clone.debug = original.debug
        clone.graphics = original.graphics
        clone.apps = original.apps
        try library.reserve(clone)
        do {
            try FileManager.default.copyItem(at: prefix, to: library.prefix(clone.id))
            try library.verify(clone.id)
            try library.save(clone)
            return clone
        } catch {
            try? library.trash(clone.id)
            throw error
        }
    }
}

public extension Library {
    func openLog(_ entry: Session) throws -> FileHandle {
        try record(entry)
        let file = output(entry)
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else {
            throw StepError("Cannot create activity log at \(file.path).")
        }
        return try FileHandle(forWritingTo: file)
    }
}
