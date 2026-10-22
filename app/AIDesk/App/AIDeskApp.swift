import SwiftUI

/// The entry point.
///
/// SwiftUI owns the scenes and may recreate views at any time. Everything
/// that must outlive a view or a window (the runtime, the projects, the
/// sessions and their terminal surfaces) belongs to `AppModel`, which the app
/// delegate creates once per launch.
@main
struct AIDeskApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("AIDesk", id: "main") {
            MainWindowView(model: appDelegate.model)
        }
        .defaultSize(width: 1280, height: 760)
        // A transparent title bar over a full-size content view: the top bar
        // of the Islands layout takes its place (14.5, `WindowChrome`).
        .windowStyle(.hiddenTitleBar)
        // The window cannot get smaller than the layout's minimum (03.10).
        .windowResizability(.contentMinSize)
        .commands {
            AppCommands(model: appDelegate.model)
        }
        Settings {
            SettingsView(
                settings: appDelegate.model.attentionSettings, recordings: appDelegate.model.recordingSettings,
                persistence: appDelegate.model.persistence, terminalFont: appDelegate.model.terminalFont,
                editor: appDelegate.model.editorSettings)
        }
    }
}
