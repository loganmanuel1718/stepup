import Foundation

public struct StepError: LocalizedError, Equatable {
    public var errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

public enum Profile: String, Codable, CaseIterable, Sendable {
    case win11, win10, win7
    public var title: String {
        switch self {
        case .win11: return "Windows 11"
        case .win10: return "Windows 10"
        case .win7: return "Windows 7"
        }
    }
}

public enum Glyph: String, Codable, Sendable {
    case notepad, wordpad, files, terminal, program, link, installer
}

public struct Shortcut: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    /// Absolute Mac path for an external file, otherwise relative to drive_c.
    public var path: String
    public var options: String
    public var glyph: Glyph
    public var lastOpened: Date?

    public init(_ name: String, _ path: String, options: String = "", glyph: Glyph = .program) {
        self.id = UUID()
        self.name = name
        self.path = path
        self.options = options
        self.glyph = glyph
    }

    public static func file(_ url: URL, drive: URL) -> Shortcut {
        let directory = drive.standardizedFileURL.path + "/"
        let absolute = url.standardizedFileURL.path
        let path = absolute.hasPrefix(directory) ? String(absolute.dropFirst(directory.count)) : absolute
        let ext = url.pathExtension.lowercased()
        return Shortcut(url.deletingPathExtension().lastPathComponent, path,
                        glyph: ext == "lnk" ? .link : ext == "msi" ? .installer : .program)
    }

    public func url(in drive: URL) -> URL {
        path.hasPrefix("/") ? URL(fileURLWithPath: path) : drive.appendingPathComponent(path)
    }

    public static func defaults(in drive: URL) -> [Shortcut] {
        [
            Shortcut("Notepad", "windows/system32/notepad.exe", glyph: .notepad),
            Shortcut("WordPad", "Program Files/Windows NT/Accessories/wordpad.exe", glyph: .wordpad),
            Shortcut("File Manager", "windows/system32/winefile.exe", glyph: .files),
            Shortcut("Command Prompt", "windows/system32/wineconsole.exe", options: "cmd.exe", glyph: .terminal)
        ].filter { FileManager.default.fileExists(atPath: $0.url(in: drive).path) }
    }
}

public struct Bottle: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var profile: Profile
    public var color: Int
    public var apps: [Shortcut]
    public var retina: Bool
    private var dxmt: Bool?
    // Older bottle manifests had only a dxmt boolean.
    private var backend: GraphicsBackend?
    public var graphics: GraphicsBackend {
        get { backend ?? (dxmt == true ? .dxmt : .wine) }
        set { backend = newValue; dxmt = nil }
    }
    public var debug: Bool
    public var created: Date

    public init(name: String, profile: Profile = .win11, color: Int = 0) {
        self.id = UUID()
        self.name = name
        self.profile = profile
        self.color = color
        apps = []
        retina = false
        debug = false
        created = .now
    }
}

public struct Session: Identifiable, Codable, Sendable {
    public let id: UUID
    public var date: Date
    public var title: String
    public var status: Int32?
    public var bottle: UUID
    public var end: Date?
    public var detail: String?

    public init(_ title: String, in bottle: UUID) {
        id = UUID()
        date = .now
        self.title = title
        self.bottle = bottle
    }
}

public enum Arguments {
    /// Split typed parameters without invoking a shell or losing DOS path separators.
    public static func parse(_ input: String) throws -> [String] {
        var result: [String] = []
        var word = ""
        var quote: Character?
        var started = false
        var slashes = 0
        for ch in input {
            if ch == "\\" {
                slashes += 1
                started = true
                continue
            }
            if ch == "\"" && quote != "'" {
                word += String(repeating: "\\", count: slashes / 2)
                if slashes % 2 == 1 { word.append(ch) }
                else { quote = quote == nil ? ch : nil }
                slashes = 0
                started = true
                continue
            }
            word += String(repeating: "\\", count: slashes)
            slashes = 0
            if ch == "'" && (quote == "'" || (!started && quote == nil)) {
                quote = quote == nil ? ch : nil
                started = true
            } else if ch.isWhitespace && quote == nil {
                if started { result.append(word) }
                word = ""
                started = false
            } else {
                word.append(ch)
                started = true
            }
        }
        guard quote == nil else { throw StepError("Close the quotation mark in the arguments.") }
        word += String(repeating: "\\", count: slashes)
        if started { result.append(word) }
        return result
    }
}
