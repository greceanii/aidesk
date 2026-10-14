import SwiftUI

/// The entry point.
///
/// SwiftUI owns the scenes and may recreate views at any time. Everything
/// that must outlive a view or a window (the runtime, the sessions, their
/// terminal surfaces) belongs to `AppModel`, which the app delegate creates
/// once per launch.
@main
struct AIDeskApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("AIDesk", id: "main") {
            MainWindowView(model: appDelegate.model)
        }
        .defaultSize(width: 1280, height: 760)
        .commands {
            TerminalCommands(model: appDelegate.model)
        }
    }
}

/// The Terminal menu: settings that apply to every terminal.
struct TerminalCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
        CommandMenu("Terminal") {
            // Option as Meta sends Option+B as ESC b (word back in both CLIs);
            // off, Option types the layout's characters (phase 02.6).
            Toggle("Use Option as Meta Key", isOn: $model.optionAsMeta)
            Divider()
            Button("Refresh Login Shell PATH") { model.refreshLoginShellPath() }
        }
    }
}
