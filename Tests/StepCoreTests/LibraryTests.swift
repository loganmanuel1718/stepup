import XCTest
@testable import StepCore

final class LibraryTests: XCTestCase {
    var library: Library!
    override func setUp() {
        library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent("StepUp tests \(UUID())"))
    }
    override func tearDown() { try? FileManager.default.removeItem(at: library.root) }

    func testArguments() throws {
        XCTAssertEqual(try Arguments.parse(#"  "C:\New Folder\one.txt" --flag "" 'two words' "#),
                       [#"C:\New Folder\one.txt"#, "--flag", "", "two words"])
        XCTAssertEqual(try Arguments.parse(#"abc\"123 x\ $HOME && touch ;"#), ["abc\"123", "x\\", "$HOME", "&&", "touch", ";"])
        XCTAssertThrowsError(try Arguments.parse("\"open"))
    }

    func testFileTypes() throws {
        let exe = URL(fileURLWithPath: "/tmp/a b.EXE")
        XCTAssertEqual(try Engine.launchArguments(file: exe, options: "--quiet"), [exe.path, "--quiet"])
        let file = URL(fileURLWithPath: "/tmp/a b.msi")
        XCTAssertEqual(try Engine.launchArguments(file: file, options: ""), ["msiexec.exe", "/i", #"Z:\tmp\a b.msi"#])
        XCTAssertEqual(try Engine.launchArguments(file: file.appendingPathExtension("lnk"), options: "").prefix(2), ["start.exe", "/unix"])
        XCTAssertThrowsError(try Engine.launchArguments(file: file.appendingPathExtension("sh"), options: ""))
    }

    func testStorageAndShortcuts() throws {
        var bottle = Bottle(name: "../../x")
        try library.reserve(bottle)
        XCTAssertThrowsError(try library.reserve(bottle))
        XCTAssertTrue(try library.load().isEmpty)
        XCTAssertTrue(library.folder(bottle.id).path.hasPrefix(library.bottles.path + "/"))
        let drive = library.drive(bottle.id)
        let desktop = drive.appendingPathComponent("users/Wine/Desktop")
        let menu = drive.appendingPathComponent("ProgramData/Microsoft/Windows/Start Menu/Programs")
        for root in [desktop, menu] {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for file in ["New app.LNK", "Uninstall.lnk", "wrong.exe"] {
                try Data().write(to: root.appendingPathComponent(file))
            }
        }
        let outside = library.root.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data().write(to: outside.appendingPathComponent("Outside.lnk"))
        try FileManager.default.createSymbolicLink(at: menu.appendingPathComponent("outside"), withDestinationURL: outside)
        bottle.apps = library.discover(bottle.id)
        XCTAssertEqual(bottle.apps.map(\.name), ["New app"])
        XCTAssertFalse(bottle.apps[0].path.hasPrefix("/"))
        try library.save(bottle)
        XCTAssertEqual(try library.load(), [bottle])
        XCTAssertThrowsError(try library.verify(bottle.id))
    }

    func testHistory() throws {
        let bottle = Bottle(name: "Test")
        try library.reserve(bottle)
        let entry = Session("Run", in: bottle.id)
        let output = try library.openLog(entry)
        try output.write(contentsOf: Data("test 123".utf8))
        try output.close()
        XCTAssertEqual(library.history(bottle.id).first?.title, "Run")
        XCTAssertEqual(library.tail(entry, bytes: 3), "123")
    }

    func testGraphicsMigration() throws {
        let original = Bottle(name: "Original")
        let encoded = try JSONEncoder().encode(original)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(try JSONDecoder().decode(Bottle.self, from: encoded).graphics, .wine)
        old["dxmt"] = true
        var upgraded = try JSONDecoder().decode(Bottle.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(upgraded.graphics, .dxmt)
        upgraded.graphics = .dxvk
        try library.reserve(upgraded)
        try library.save(upgraded)
        XCTAssertEqual(try library.load().first?.graphics, .dxvk)
        upgraded.graphics = .wine
        try library.save(upgraded)
        XCTAssertEqual(try library.load().first?.graphics, .wine)
    }

    func testLiveWine() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STEPUP_LIVE_TEST"] == "1")
        let runtime = try Engine.detect()
        let item = Bottle(name: "Test")
        try library.reserve(item)
        let activity = Session("Live Wine", in: item.id)
        let log = try library.openLog(activity)
        defer {
            try? runtime.stop(library.prefix(item.id))
            try? log.close()
        }
        let created = try runtime.create(item, library: library, log: log)
        XCTAssertEqual(created.apps.count, 4)
        let command = Shortcut("Command", "windows/system32/cmd.exe", options: "/d /c ver")
        XCTAssertEqual(try runtime.launch(command, in: item, library: library, log: log), 0)
        let text = library.tail(activity)
        print(text.suffix(800))
        XCTAssertTrue(text.contains("Windows 10.0.22") || text.contains("Windows 10.0.26"))
        if let fixture = ProcessInfo.processInfo.environment["STEPUP_TEST_MSI"] {
            let msi = Shortcut("Install fixture", fixture, options: "/qn", glyph: .installer)
            XCTAssertEqual(try runtime.launch(msi, in: item, library: library, log: log), 0)
            let proof = try XCTUnwrap(library.discover(item.id).first { $0.name == "MSI Proof" })
            XCTAssertEqual(try runtime.launch(proof, in: item, library: library, log: log), 0)
            let output = library.drive(item.id).appendingPathComponent("stepup-msi-proof.txt")
            for _ in 0..<150 {
                if FileManager.default.fileExists(atPath: output.path) { break }
                Thread.sleep(forTimeInterval: 0.1)
            }
            XCTAssertTrue(try String(contentsOf: output, encoding: .utf8).contains("msi-ok"))
            print("MSI Proof installed and ran from its Windows desktop shortcut.")
        }
        try runtime.stop(library.prefix(item.id))
        if let path = ProcessInfo.processInfo.environment["STEPUP_TEST_D3D"] {
            var accelerated = created
            accelerated.graphics = .dxmt
            try runtime.setGraphics(accelerated, library: library)
            let probe = Shortcut("Graphics check", path)
            XCTAssertEqual(try runtime.launch(probe, in: accelerated, library: library, log: log), 0)
            print(library.tail(activity).suffix(420))
            try runtime.stop(library.prefix(item.id))
            if runtime.supports(.dxvk) {
                var steam = created
                steam.graphics = .dxvk
                try runtime.setGraphics(steam, library: library)
                try runtime.checkGraphics(steam, library: library)
                XCTAssertThrowsError(try runtime.checkGraphics(accelerated, library: library))
                let env = runtime.environment(library.prefix(item.id), graphics: .dxvk)
                XCTAssertEqual(env["STEAM_RUNTIME"], "0")
                XCTAssertEqual(env["DXVK_ASYNC"], "1")
                XCTAssertNil(runtime.environment(library.prefix(item.id))["STEAM_RUNTIME"])
                XCTAssertEqual(try runtime.launch(command, in: steam, library: library, log: log), 0)
                try runtime.stop(library.prefix(item.id))
                print("DXMT to DXVK migration and launch passed.")
            }
            try runtime.setGraphics(created, library: library)
            XCTAssertThrowsError(try runtime.checkGraphics(accelerated, library: library))
        }
        let copy = try runtime.duplicate(created, named: "Copy", library: library)
        defer { try? runtime.stop(library.prefix(copy.id)) }
        XCTAssertNotEqual(copy.id, item.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.apps[0].url(in: library.drive(copy.id)).path))
        XCTAssertEqual(try runtime.launch(command, in: copy, library: library, log: log), 0)
        XCTAssertFalse(try runtime.running(library.prefix(item.id)))
    }
}
