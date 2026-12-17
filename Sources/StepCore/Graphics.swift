import Foundation

public enum GraphicsBackend: String, Codable, Sendable, CaseIterable {
    case wine, dxmt, dxvk
    public var title: String {
        switch self {
        case .wine: return "Wine default"
        case .dxmt: return "DXMT · Direct3D 11 via Metal"
        case .dxvk: return "DXVK · Recommended for Steam"
        }
    }
}

extension Engine {
    private struct Driver {
        let wine: URL
        let dxmt: URL
        let dxvk: URL
        let destination: String

        func source(_ backend: GraphicsBackend) -> URL {
            switch backend {
            case .wine: return wine
            case .dxmt: return dxmt
            case .dxvk: return dxvk
            }
        }
    }

    private var driverFiles: [Driver] {
        let home = wine.deletingLastPathComponent().deletingLastPathComponent()
        let libraries = home.deletingLastPathComponent()
        return [("x64", "x86_64-windows", "system32"), ("x32", "i386-windows", "syswow64")].flatMap { arch, wineArch, folder in
            ["d3d11.dll", "dxgi.dll", "d3d10core.dll"].map { file in
                let wineFile = home.appendingPathComponent("lib/wine/\(wineArch)/\(file)")
                let vkFile = libraries.appendingPathComponent("DXVK/\(arch)/\(file)")
                // WhiskyWine 4.8.11 supplies native DXGI for x86 only. Its x64
                // D3D11 uses Wine's own DXGI, never a leftover DXMT library.
                let builtin = arch == "x64" && file == "dxgi.dll" && !FileManager.default.fileExists(atPath: vkFile.path)
                return Driver(wine: wineFile, dxmt: libraries.appendingPathComponent("DXMT/\(arch)/\(file)"),
                              dxvk: builtin ? wineFile : vkFile, destination: "windows/\(folder)/\(file)")
            }
        }
    }

    public func supports(_ backend: GraphicsBackend) -> Bool {
        if backend == .wine { return true }
        let home = wine.deletingLastPathComponent().deletingLastPathComponent()
        let bridge = backend == .dxmt ? "winemetal.so" : "winevulkan.so"
        return FileManager.default.isReadableFile(atPath: home.appendingPathComponent("lib/wine/x86_64-unix/\(bridge)").path)
            && driverFiles.allSatisfy {
                FileManager.default.isReadableFile(atPath: $0.source(backend).path)
                    && FileManager.default.isReadableFile(atPath: $0.wine.path)
            }
    }

    /// Validate every destination before changing any file. Preserve unknown
    /// third-party graphics libraries and reject symlinks outside the prefix.
    public func setGraphics(_ bottle: Bottle, library: Library) throws {
        try library.verify(bottle.id)
        guard supports(bottle.graphics) else { throw StepError("Missing graphics libraries for \(bottle.graphics.title).") }
        guard try !running(library.prefix(bottle.id)) else {
            throw StepError("Stop the bottle before changing graphics.")
        }
        let disk = library.drive(bottle.id)
        let fm = FileManager.default
        var changes: [(url: URL, before: Data, after: Data)] = []
        for driver in driverFiles {
            let url = disk.appendingPathComponent(driver.destination)
            guard url.resolvingSymlinksInPath().path == disk.resolvingSymlinksInPath().appendingPathComponent(driver.destination).path,
                  (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else {
                throw StepError("Unexpected graphics library path at \(url.path).")
            }
            let source = driver.source(bottle.graphics)
            if fm.contentsEqual(atPath: url.path, andPath: source.path) { continue }
            guard GraphicsBackend.allCases.contains(where: {
                fm.contentsEqual(atPath: url.path, andPath: driver.source($0).path)
            }) else {
                throw StepError("\(url.lastPathComponent) is customized or from another runtime. Create a fresh bottle to change graphics safely.")
            }
            changes.append((url, try Data(contentsOf: url), try Data(contentsOf: source)))
        }
        var applied = 0
        do {
            for change in changes {
                try change.after.write(to: change.url, options: .atomic)
                applied += 1
            }
        } catch {
            for change in changes.prefix(applied) { try? change.before.write(to: change.url, options: .atomic) }
            throw error
        }
    }

    func checkGraphics(_ bottle: Bottle, library: Library) throws {
        guard bottle.graphics != .wine else { return }
        let disk = library.drive(bottle.id)
        guard supports(bottle.graphics), driverFiles.allSatisfy({
            FileManager.default.contentsEqual(atPath: disk.appendingPathComponent($0.destination).path,
                                             andPath: $0.source(bottle.graphics).path)
        }) else {
            throw StepError("The selected graphics files no longer match. Check the runtime and graphics settings.")
        }
    }
}
