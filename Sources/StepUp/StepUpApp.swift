import SwiftUI
import StepCore

@main
struct StepUpApp: App {
    @StateObject private var model = Workspace()

    var body: some Scene {
        Window("StepUp", id: "main") {
            ContentView()
                .environmentObject(model)
                .onAppear { model.start() }
                .onOpenURL { url in model.openFile(url) }
        }
        .defaultSize(width: 1080, height: 760)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Bottle…") { model.sheet = .new }.keyboardShortcut("n")
                Button("Run File…") { model.pick(.run) }.keyboardShortcut("o")
                    .disabled(model.current == nil)
                Button("Install Application…") { model.pick(.install) }.keyboardShortcut("i")
                    .disabled(model.current == nil)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.sheet = .runtime }.keyboardShortcut(",")
            }
        }
    }
}
