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
        .defaultSize(width: 1100, height: 720)
    }
}
